import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { decideModeration, parseMetadata } from "./moderation.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  const json = (body: Record<string, unknown>, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });

  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  // Keep Supabase's deployed JWT verification enabled.
  if (!req.headers.get("authorization")) {
    return json({ error: "authentication_required" }, 401);
  }

  const apiKey = Deno.env.get("OPENAI_API_KEY");
  if (!apiKey) {
    return json({
      decision: "blocked",
      reason: "moderation_unavailable",
      publish_authorized: false,
    }, 503);
  }

  let payload: unknown;
  try {
    payload = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const metadata = parseMetadata(payload);
  if (!metadata.ok) return json({ error: "invalid_metadata" }, 400);

  try {
    const response = await fetch("https://api.openai.com/v1/moderations", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: "omni-moderation-latest",
        input: [metadata.title, metadata.description].filter(Boolean).join(
          "\n\n",
        ),
      }),
      signal: AbortSignal.timeout(12000),
    });

    if (!response.ok) {
      return json({
        decision: "blocked",
        reason: "moderation_unavailable",
        publish_authorized: false,
      }, 503);
    }

    const result = await response.json();
    const decision = decideModeration(result);
    if (decision.decision === "blocked") return json(decision, 503);
    return json({ ...decision, scope: "title_and_description_only" });
  } catch {
    return json({
      decision: "blocked",
      reason: "moderation_unavailable",
      publish_authorized: false,
    }, 503);
  }
});
