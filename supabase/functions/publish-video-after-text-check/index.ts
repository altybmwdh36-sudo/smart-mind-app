import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { checkMetadataText } from "../moderate-video-metadata/moderation.ts";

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
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authorization = req.headers.get("authorization") ?? "";
  const token = authorization.replace(/^Bearer\\s+/i, "");
  if (!token || token === authorization) {
    return json({ error: "authentication_required" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const secretKeysRaw = Deno.env.get("SUPABASE_SECRET_KEYS");
  let serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (secretKeysRaw) {
    try {
      serviceRoleKey = JSON.parse(secretKeysRaw).default ?? serviceRoleKey;
    } catch {
      return json({ error: "publishing_service_unavailable" }, 503);
    }
  }
  if (!supabaseUrl || !serviceRoleKey) {
    return json({ error: "publishing_service_unavailable" }, 503);
  }

  let payload: unknown;
  try {
    payload = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const data = payload && typeof payload === "object"
    ? payload as Record<string, unknown>
    : {};
  const title = typeof data.title === "string" ? data.title.trim() : "";
  const description = typeof data.description === "string"
    ? data.description.trim()
    : "";
  if (title.length < 3 || title.length > 140 || description.length > 2000) {
    return json({ error: "invalid_metadata" }, 400);
  }
  const metadata = { title, description };

  const objectPath = typeof data.storage_path === "string"
    ? data.storage_path
    : "";
  const pathParts = objectPath.split("/");
  if (
    pathParts.length !== 2 ||
    pathParts[0].length === 0 ||
    pathParts[1].length === 0 ||
    pathParts[1].includes("..")
  ) {
    return json({ error: "invalid_storage_path" }, 400);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  try {
    const { data: authData, error: authError } = await admin.auth.getUser(token);
    const user = authData.user;
    if (authError || !user) return json({ error: "invalid_session" }, 401);

    if (!objectPath.startsWith(`${user.id}/`)) {
      return json({ error: "storage_path_not_owned" }, 403);
    }

    const [
      { data: profile, error: profileError },
      { data: ban, error: banError },
    ] = await Promise.all([
      admin.from("profiles").select("username, role").eq("id", user.id)
        .maybeSingle(),
      admin.from("smart_mind_bans").select("id").eq("user_id", user.id)
        .is("revoked_at", null).limit(1).maybeSingle(),
    ]);
    if (profileError || banError) {
      return json({ error: "account_check_failed" }, 503);
    }
    if (!profile || (profile.username ?? "").trim().length < 2) {
      return json({ error: "profile_incomplete" }, 403);
    }
    if (ban) return json({ error: "account_banned" }, 403);

    const role = String(profile.role ?? "member");
    let privileged = role === "admin" || role === "super_admin";
    if (!privileged) {
      const { data: owner } = await admin.from("smart_mind_owners")
        .select("user_id").eq("user_id", user.id).maybeSingle();
      const { data: manager } = await admin.from("smart_mind_managers")
        .select("user_id").eq("user_id", user.id).maybeSingle();
      privileged = Boolean(owner || manager);
    }
    if (!privileged) {
      const { data: subscription, error: subscriptionError } = await admin
        .from("subscriptions").select("status, plan").eq("user_id", user.id)
        .maybeSingle();
      if (subscriptionError) {
        return json({ error: "subscription_check_failed" }, 503);
      }
      if (
        role !== "member" || !subscription ||
        subscription.status !== "active" || subscription.plan !== "free"
      ) {
        return json({ error: "active_free_membership_required" }, 403);
      }
    }

    const bucket = admin.storage.from("smart-mind-videos");
    const { data: objects, error: listError } = await bucket.list(user.id, {
      limit: 100,
      search: pathParts[1],
    });
    if (listError) {
      return json({ error: "uploaded_video_check_failed" }, 503);
    }
    if (!objects?.some((item) => item.name === pathParts[1])) {
      return json({ error: "uploaded_video_not_found" }, 404);
    }

    const { data: existing, error: existingError } = await admin
      .from("video_submissions").select("id").eq("storage_path", objectPath)
      .maybeSingle();
    if (existingError) {
      return json({ error: "submission_check_failed" }, 503);
    }
    if (existing) {
      return json({
        decision: "published",
        video_id: existing.id,
        duplicate: true,
      });
    }

    let moderationResponse: Response;
    try {
      moderationResponse = await fetch(
        "https://api.openai.com/v1/moderations",
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${openAiKey}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            model: "omni-moderation-latest",
            input: [metadata.title, metadata.description].filter(Boolean).join(
              "\n\n",
            ),
          }),
          signal: AbortSignal.timeout(12000),
        },
      );
    } catch {
      return json({ error: "moderation_unavailable_retry" }, 503);
    }
    if (!moderationResponse.ok) {
      return json({ error: "moderation_unavailable_retry" }, 503);
    }

    let moderationPayload: unknown;
    try {
      moderationPayload = await moderationResponse.json();
    } catch {
      return json({ error: "moderation_response_invalid" }, 503);
    }
    const results = moderationPayload && typeof moderationPayload === "object"
      ? (moderationPayload as {
        results?: Array<
          { flagged?: unknown; categories?: Record<string, boolean> }
        >;
      }).results
      : undefined;
    const moderation = results?.[0];
    if (!moderation || typeof moderation.flagged !== "boolean") {
      return json({ error: "moderation_response_invalid" }, 503);
    }
    const categories = moderation.categories ?? {};
    if (moderation.flagged) {
      const { error: cleanupError } = await bucket.remove([objectPath]);
      if (cleanupError) {
        return json({ error: "rejected_video_cleanup_failed" }, 503);
      }
      return json({
        decision: "rejected",
        reason: "content_policy_violation",
        matched_terms: textCheck.matched_terms,
        scope: "title_and_description_only",
      });
    }

    let channelId: string | null = null;
    if (typeof data.channel_id === "string" && data.channel_id.length > 0) {
      const { data: channel, error: channelError } = await admin.from(
        "channels",
      )
        .select("id").eq("id", data.channel_id).eq("owner_id", user.id)
        .maybeSingle();
      if (channelError) return json({ error: "channel_check_failed" }, 503);
      if (!channel) return json({ error: "channel_not_owned" }, 403);
      channelId = channel.id;
    }

    const videoUrl = bucket.getPublicUrl(objectPath).data.publicUrl;
    const { data: submission, error: insertError } = await admin
      .from("video_submissions")
      .insert({
        user_id: user.id,
        title: metadata.title,
        description: metadata.description,
        video_url: videoUrl,
        storage_path: objectPath,
        status: "approved",
        ...(channelId ? { channel_id: channelId } : {}),
      })
      .select("id")
      .single();

    if (insertError || !submission) {
      return json({ error: "publication_record_failed_retry" }, 503);
    }

    return json({
      decision: "published",
      video_id: submission.id,
      scope: "title_and_description_only",
    });
  } catch {
    return json({ error: "publishing_service_unavailable" }, 503);
  }
});
