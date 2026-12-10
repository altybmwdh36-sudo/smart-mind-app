import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { checkMetadataText, validateMetadata } from "./moderation.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "method_not_allowed" }, 405);
  }
  // JWT verification is enforced by the Supabase Edge Function gateway.
  if (!req.headers.get("authorization")) {
    return json({ error: "authentication_required" }, 401);
  }

  let payload: unknown;
  try {
    payload = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const metadata = validateMetadata(payload);
  if (!metadata.ok) {
    return json({ error: "invalid_metadata" }, 400);
  }

  const result = checkMetadataText(metadata.title, metadata.description);
  if (result.decision === "rejected") {
    return json({
      decision: "blocked",
      reason: "blocked_term_detected",
      matched_terms: result.matched_terms,
      publish_authorized: false,
      scope: "title_and_description_only",
    });
  }
  return json({
    decision: "clear",
    matched_terms: [],
    publish_authorized: true,
    scope: "title_and_description_only",
  });
});
