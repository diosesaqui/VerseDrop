/**
 * Verse Drop API: themed practice packs chosen by Claude.
 *
 * Claude only picks verse REFERENCES and writes short clue lines. It never
 * writes verse text: the app looks every reference up in its bundled KJV and
 * drops any that don't exist or aren't playable.
 *
 * Cost control: only the fixed themes below are accepted, and each pack is
 * cached in KV per theme per calendar month, so Claude runs about six times a
 * month in total, not once per player.
 */
import Anthropic from "@anthropic-ai/sdk";

export interface Env {
  ANTHROPIC_API_KEY: string;
  PACKS: KVNamespace;
}

export const THEMES: Record<string, string> = {
  peace: "Peace in the storm: verses about God's peace in anxiety, fear and trouble",
  courage: "Courage: verses about strength, boldness and not being afraid",
  "words-of-jesus": "Words of Jesus: things Jesus said in the Gospels",
  promises: "God's promises: verses where God promises provision, presence, rest or salvation",
  love: "Love: God's love for us and how we love one another",
  praise: "Psalms of praise: verses of praise and thanksgiving, mostly from Psalms",
};

export const BOOKS = [
  "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy", "Joshua", "Judges", "Ruth",
  "1 Samuel", "2 Samuel", "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles", "Ezra",
  "Nehemiah", "Esther", "Job", "Psalms", "Proverbs", "Ecclesiastes", "Song of Solomon",
  "Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel", "Hosea", "Joel", "Amos",
  "Obadiah", "Jonah", "Micah", "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah",
  "Malachi", "Matthew", "Mark", "Luke", "John", "Acts", "Romans", "1 Corinthians",
  "2 Corinthians", "Galatians", "Ephesians", "Philippians", "Colossians", "1 Thessalonians",
  "2 Thessalonians", "1 Timothy", "2 Timothy", "Titus", "Philemon", "Hebrews", "James",
  "1 Peter", "2 Peter", "1 John", "2 John", "3 John", "Jude", "Revelation",
];

export interface PackItem {
  reference: string;
  clue: string | null;
}

export interface Pack {
  theme: string;
  title: string;
  items: PackItem[];
}

const PACK_SCHEMA = {
  type: "object",
  properties: {
    title: { type: "string" },
    items: {
      type: "array",
      items: {
        type: "object",
        properties: {
          reference: { type: "string" },
          clue: { type: "string" },
        },
        required: ["reference", "clue"],
        additionalProperties: false,
      },
    },
  },
  required: ["title", "items"],
  additionalProperties: false,
} as const;

const SYSTEM_PROMPT = `You choose Bible verses for Verse Drop, a daily Bible verse puzzle where players rebuild a verse from shuffled word tiles. The app shows the King James Version text from its own bundled copy, so you only supply references.

For the theme you're given, choose 15 single verses that a Christian player would find encouraging and recognisable, mixing well-known and lesser-known ones. Each verse should read as a complete thought on its own and have roughly 8 to 40 words in the KJV. Avoid genealogies, lists of names and verses that need the surrounding passage to make sense.

Write each reference as "Book Chapter:Verse" using exactly one of these book names: ${BOOKS.join(", ")}. One verse per reference, no ranges.

For each verse write a clue of at most 100 characters that gives context, such as who is speaking or what is happening. The clue must not quote or paraphrase the verse's own words, because the player is trying to rebuild them. Give the pack a short title of at most 30 characters.`;

const MODEL = "claude-opus-5-5";

function json(body: unknown, status = 200, extraHeaders: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", ...extraHeaders },
  });
}

const REFERENCE_PATTERN = /^(.+) (\d{1,3}):(\d{1,3})$/;

/** Shape check of Claude's output. The app checks every reference against the Bible again. */
export function cleanPack(theme: string, raw: unknown): Pack | null {
  if (typeof raw !== "object" || raw === null) return null;
  const obj = raw as { title?: unknown; items?: unknown };
  if (typeof obj.title !== "string" || !Array.isArray(obj.items)) return null;
  const seen = new Set<string>();
  const items: PackItem[] = [];
  for (const entry of obj.items) {
    if (typeof entry !== "object" || entry === null) continue;
    const { reference, clue } = entry as { reference?: unknown; clue?: unknown };
    if (typeof reference !== "string") continue;
    const ref = reference.trim();
    const match = REFERENCE_PATTERN.exec(ref);
    if (!match || !BOOKS.includes(match[1]) || seen.has(ref)) continue;
    seen.add(ref);
    const cleanClue = typeof clue === "string" && clue.trim().length > 0 && clue.length <= 140 ? clue.trim() : null;
    items.push({ reference: ref, clue: cleanClue });
    if (items.length >= 20) break;
  }
  if (items.length < 5) return null;
  return { theme, title: obj.title.trim().slice(0, 40) || theme, items };
}

async function generatePack(env: Env, theme: string): Promise<Pack | null> {
  const client = new Anthropic({ apiKey: env.ANTHROPIC_API_KEY });
  const response = await client.beta.messages.create({
    model: MODEL,
    max_tokens: 16000,
    betas: ["server-side-fallback-2026-07-01"],
    fallbacks: "default",
    output_config: {
      effort: "low",
      format: { type: "json_schema", schema: PACK_SCHEMA },
    },
    system: SYSTEM_PROMPT,
    messages: [{ role: "user", content: `Theme: ${THEMES[theme]}` }],
  });
  if (response.stop_reason === "refusal" || response.stop_reason === "max_tokens") return null;
  const text = response.content
    .map((block) => (block.type === "text" ? block.text : ""))
    .join("");
  try {
    return cleanPack(theme, JSON.parse(text));
  } catch {
    return null;
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (request.method !== "GET") return json({ error: "method not allowed" }, 405);

    if (url.pathname === "/v1/themes") {
      return json(Object.keys(THEMES), 200, { "cache-control": "public, max-age=86400" });
    }

    if (url.pathname === "/v1/pack") {
      const theme = url.searchParams.get("theme") ?? "";
      if (!(theme in THEMES)) return json({ error: "unknown theme" }, 404);

      const month = new Date().toISOString().slice(0, 7); // YYYY-MM, UTC
      const key = `pack:v1:${theme}:${month}`;
      const cached = await env.PACKS.get(key);
      if (cached) {
        return new Response(cached, {
          headers: { "content-type": "application/json; charset=utf-8", "cache-control": "public, max-age=3600" },
        });
      }

      let pack: Pack | null = null;
      try {
        pack = await generatePack(env, theme);
      } catch (error) {
        console.error("pack generation failed", theme, error);
      }
      if (!pack) return json({ error: "pack unavailable, try later" }, 503);

      const body = JSON.stringify(pack);
      await env.PACKS.put(key, body, { expirationTtl: 60 * 60 * 24 * 40 });
      return new Response(body, {
        headers: { "content-type": "application/json; charset=utf-8", "cache-control": "public, max-age=3600" },
      });
    }

    return json({ error: "not found" }, 404);
  },
};
