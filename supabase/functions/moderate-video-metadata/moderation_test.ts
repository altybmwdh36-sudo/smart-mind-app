import { assertEquals } from "jsr:@std/assert@1";
import { decideModeration, parseMetadata } from "./moderation.ts";

Deno.test("metadata validation trims valid title and description", () => {
  assertEquals(
    parseMetadata({ title: "  Science  ", description: " lesson " }),
    {
      ok: true,
      title: "Science",
      description: "lesson",
    },
  );
});

Deno.test("metadata validation rejects too-short title", () => {
  assertEquals(parseMetadata({ title: "x", description: "" }), { ok: false });
});

Deno.test("flagged text is rejected automatically, never sent to human review", () => {
  assertEquals(
    decideModeration({
      results: [{ flagged: true, categories: { harassment: true } }],
    }),
    {
      decision: "rejected",
      reason: "content_policy_violation",
      categories: { harassment: true },
      publish_authorized: false,
    },
  );
});

Deno.test("clear text is only text-clear, not publish approval", () => {
  assertEquals(decideModeration({ results: [{ flagged: false }] }), {
    decision: "text_clear",
    categories: {},
    publish_authorized: false,
  });
});

Deno.test("missing provider result fails closed", () => {
  assertEquals(decideModeration({}), {
    decision: "blocked",
    reason: "invalid_moderation_response",
    publish_authorized: false,
  });
});
