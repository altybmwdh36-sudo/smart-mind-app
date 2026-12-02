export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (request.method === "OPTIONS") {
      return new Response(null, { headers: corsHeaders() });
    }
    if (request.method !== "GET" || url.pathname !== "/search") {
      return json({ error: "Not found" }, 404);
    }
    if (!env.YOUTUBE_API_KEY) {
      return json({ error: "YouTube API key is not configured on the server" }, 503);
    }

    const query = (url.searchParams.get("q") || "").trim().slice(0, 120);
    if (!query) return json({ error: "q is required" }, 400);

    const requestedLimit = Number.parseInt(url.searchParams.get("limit") || "8", 10);
    const maxResults = Number.isFinite(requestedLimit)
      ? Math.min(Math.max(requestedLimit, 1), 25)
      : 8;

    const apiUrl = new URL("https://www.googleapis.com/youtube/v3/search");
    apiUrl.search = new URLSearchParams({
      key: env.YOUTUBE_API_KEY,
      part: "snippet",
      type: "video",
      q: query,
      maxResults: String(maxResults),
      safeSearch: "strict",
      videoEmbeddable: "true",
      videoSyndicated: "true",
      relevanceLanguage: "ar",
    }).toString();

    const upstream = await fetch(apiUrl.toString(), {
      headers: { Accept: "application/json" },
      cf: { cacheTtl: 60, cacheEverything: true },
    });
    const payload = await upstream.json().catch(() => ({}));
    if (!upstream.ok) {
      const message = payload?.error?.message || "YouTube API request failed";
      return json({ error: message }, upstream.status);
    }

    const items = (payload.items || [])
      .filter((item) => item?.id?.videoId && item?.snippet?.title)
      .map((item) => ({
        id: item.id.videoId,
        title: item.snippet.title,
        description: item.snippet.description || "",
        thumbnailUrl:
          item.snippet.thumbnails?.high?.url ||
          item.snippet.thumbnails?.medium?.url ||
          item.snippet.thumbnails?.default?.url ||
          null,
      }));

    return json({ items }, 200, { "Cache-Control": "public, max-age=60" });
  },
};

function corsHeaders() {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type",
    "Vary": "Origin",
  };
}

function json(value, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(value), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...corsHeaders(),
      ...extraHeaders,
    },
  });
}
