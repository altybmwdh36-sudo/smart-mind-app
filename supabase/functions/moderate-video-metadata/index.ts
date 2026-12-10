import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type ModerationResponse = {
  results?: Array<{
    flagged?: boolean;
    categories?: Record<string, boolean>;
  }>;
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const json = (body: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });

  if (req.method !== "POST") {
    return json({ error: "method_not_allowed" }, 405);
  }

  // Supabase's deployed Edge Function JWT verification must remain enabled.
  if (!req.headers.get("authorization")) {
    return json({ error: "authentication_required" }, 401);
  }

  const apiKey = Deno.env.get("OPENAI_API_KEY");
  if (!apiKey) {
    return json({ decision: "blocked", reason: "moderation_unavailable" }, 503);
  }

  let payload: { title?: unknown; description?: unknown };
  try {
    payload = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const title = typeof payload.title === "string" ? payload.title.trim() : "";
  const description =
    typeof payload.description === "string" ? payload.description.trim() : "";

  if (title.length < 3 || title.length > 140 || description.length > 2000) {
    return json({ error: "invalid_metadata" }, 400);
  }

  const input = [title, description].filter(Boolean).join("\n\n");

  try {
    const response = await fetch("https://api.openai.com/v1/moderations", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: "omni-moderation-latest",
        input,
      }),
      signal: AbortSignal.timeout(12000),
    });

    if (!response.ok) {
      // Fail closed: provider errors must never be interpreted as approval.
      return json({ decision: "blocked", reason: "moderation_unavailable" }, 503);
    }

    const result = (await response.json()) as ModerationResponse;
    const moderation = result.results?.[0];
    if (!moderation || typeof moderation.flagged !== "boolean") {
      return json({ decision: "blocked", reason: "invalid_moderation_response" }, 503);
    }

    return json({
      decision: moderation.flagged ? "needs_review" : "text_clear",
      categories: moderation.categories ?? {},
      scope: "title_and_description_only",
      publish_authorized: false,
    });
  } catch {
    // Timeouts and network errors also fail closed.
    return json({ decision: "blocked", reason: "moderation_unavailable" }, 503);
  }
});
