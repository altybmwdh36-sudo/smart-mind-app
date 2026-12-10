export type ModerationResponse = {
  results?: Array<{
    flagged?: boolean;
    categories?: Record<string, boolean>;
  }>;
};

export type ModerationDecision =
  | {
    decision: "text_clear";
    categories: Record<string, boolean>;
    publish_authorized: false;
  }
  | {
    decision: "rejected";
    reason: "content_policy_violation";
    categories: Record<string, boolean>;
    publish_authorized: false;
  }
  | {
    decision: "blocked";
    reason: "moderation_unavailable" | "invalid_moderation_response";
    publish_authorized: false;
  };

export function parseMetadata(payload: unknown):
  | { ok: true; title: string; description: string }
  | { ok: false } {
  if (!payload || typeof payload !== "object") return { ok: false };
  const data = payload as Record<string, unknown>;
  const title = typeof data.title === "string" ? data.title.trim() : "";
  const description = typeof data.description === "string"
    ? data.description.trim()
    : "";
  if (title.length < 3 || title.length > 140 || description.length > 2000) {
    return { ok: false };
  }
  return { ok: true, title, description };
}

export function decideModeration(
  result: ModerationResponse,
): ModerationDecision {
  const moderation = result.results?.[0];
  if (!moderation || typeof moderation.flagged !== "boolean") {
    return {
      decision: "blocked",
      reason: "invalid_moderation_response",
      publish_authorized: false,
    };
  }
  return {
    ...(moderation.flagged
      ? {
        decision: "rejected" as const,
        reason: "content_policy_violation" as const,
      }
      : { decision: "text_clear" as const }),
    categories: moderation.categories ?? {},
    publish_authorized: false,
  };
}
