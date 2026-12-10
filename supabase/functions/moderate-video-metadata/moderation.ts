const BLOCKED_TERMS = [
  // Conservative starter list. Add/remove exact words and phrases after owner review.
  "يا غبي",
  "غبي",
  "احمق",
  "أحمق",
  "كلب",
  "حيوان",
  "لعنة",
  "تباً",
  "fuck",
  "shit",
  "bitch",
  "asshole",
];

export type TextCheckResult =
  | { decision: "clear"; matched_terms: string[] }
  | { decision: "rejected"; matched_terms: string[] };

function normalizeText(value: string): string {
  return value
    .normalize("NFKC")
    .toLocaleLowerCase()
    .replace(/[\u064B-\u065F\u0670\u0640]/g, "")
    .replace(/[أإآ]/g, "ا")
    .replace(/ى/g, "ي")
    .replace(/ؤ/g, "و")
    .replace(/ئ/g, "ي")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .trim()
    .replace(/\s+/g, " ");
}

export function checkMetadataText(
  title: string,
  description: string,
): TextCheckResult {
  const normalized = normalizeText(`${title} ${description}`);
  const matched = BLOCKED_TERMS.filter((term) => {
    const normalizedTerm = normalizeText(term);
    return normalizedTerm.length > 0 &&
      ` ${normalized} `.includes(` ${normalizedTerm} `);
  });
  return matched.length > 0
    ? { decision: "rejected", matched_terms: matched }
    : { decision: "clear", matched_terms: [] };
}

export function validateMetadata(payload: unknown):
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
