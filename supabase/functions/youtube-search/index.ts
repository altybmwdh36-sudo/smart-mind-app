const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};

const cache = new Map<string, { expiresAt: number; body: unknown }>();
const CACHE_TTL_MS = 5 * 60 * 1000;

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "GET") {
    return json({ error: "Method not allowed" }, 405);
  }

  const apiKey = Deno.env.get("YOUTUBE_API_KEY");
  if (!apiKey) {
    return json({ error: "لم يتم ضبط سر YOUTUBE_API_KEY على الخادم." }, 503);
  }

  const url = new URL(req.url);
  const query = (url.searchParams.get("q") ?? "").trim().slice(0, 180);
  const requestedLimit = Number.parseInt(url.searchParams.get("limit") ?? "12", 10);
  const limit = Number.isFinite(requestedLimit)
    ? Math.min(25, Math.max(1, requestedLimit))
    : 12;

  if (!query) {
    return json({ items: [] });
  }

  const cacheKey = `${query.toLocaleLowerCase()}:${limit}`;
  const cached = cache.get(cacheKey);
  if (cached && cached.expiresAt > Date.now()) {
    return json(cached.body, 200, { "Cache-Control": "public, max-age=60" });
  }

  const youtubeUrl = new URL("https://www.googleapis.com/youtube/v3/search");
  youtubeUrl.search = new URLSearchParams({
    key: apiKey,
    part: "snippet",
    type: "video",
    q: query,
    maxResults: String(limit),
    safeSearch: "strict",
    videoEmbeddable: "true",
    regionCode: "YE",
  }).toString();

  const upstream = await fetch(youtubeUrl, {
    headers: { "Accept": "application/json" },
  });

  if (!upstream.ok) {
    const details = await upstream.text();
    console.error("YouTube API request failed:", upstream.status, details);
    return json({
      error: upstream.status === 403
        ? "رفض YouTube الطلب أو انتهت حصة البحث اليومية. تحقق من تفعيل API والحصة."
        : "تعذّر جلب نتائج YouTube حالياً.",
    }, upstream.status === 403 ? 429 : 502);
  }

  const data = await upstream.json();
  const items = Array.isArray(data.items) ? data.items.map((item: any) => {
    const id = item?.id?.videoId;
    const snippet = item?.snippet ?? {};
    const thumbnails = snippet.thumbnails ?? {};
    const thumbnailUrl = thumbnails.high?.url ?? thumbnails.medium?.url ?? thumbnails.default?.url ?? "";
    return {
      id: typeof id === "string" ? id : "",
      title: typeof snippet.title === "string" ? snippet.title : "",
      description: typeof snippet.description === "string" ? snippet.description : "",
      thumbnailUrl,
    };
  }).filter((item: { id: string }) => item.id.length > 0) : [];

  const body = { items };
  cache.set(cacheKey, { expiresAt: Date.now() + CACHE_TTL_MS, body });
  return json(body, 200, { "Cache-Control": "public, max-age=60" });
});

function json(body: unknown, status = 200, extraHeaders: Record<string, string> = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
      ...extraHeaders,
    },
  });
}
