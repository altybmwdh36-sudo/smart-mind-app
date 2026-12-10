import { assertEquals } from "jsr:@std/assert@1";
import { checkMetadataText, validateMetadata } from "./moderation.ts";

Deno.test("metadata validation trims valid title and description", () => {
  assertEquals(
    validateMetadata({ title: "  Science  ", description: " lesson " }),
    { ok: true, title: "Science", description: "lesson" },
  );
});

Deno.test("metadata validation rejects too-short title", () => {
  assertEquals(validateMetadata({ title: "x", description: "" }), {
    ok: false,
  });
});

Deno.test("blocked Arabic terms are rejected", () => {
  assertEquals(checkMetadataText("درس غبي", ""), {
    decision: "rejected",
    matched_terms: ["غبي"],
  });
});

Deno.test("Arabic letter variants and diacritics are normalized", () => {
  assertEquals(checkMetadataText("أَحْمَق", ""), {
    decision: "rejected",
    matched_terms: ["احمق"],
  });
});

Deno.test("blocked English terms are rejected", () => {
  assertEquals(checkMetadataText("A shit video", ""), {
    decision: "rejected",
    matched_terms: ["shit"],
  });
});

Deno.test("ordinary educational text passes", () => {
  assertEquals(checkMetadataText("درس العلوم", "شرح مبسط للتجربة"), {
    decision: "clear",
    matched_terms: [],
  });
});
