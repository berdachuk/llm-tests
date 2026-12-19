// Close the gap above the best proven prompt. Walk chars up until the first hard fail.
const BASE = "http://127.0.0.1:18098";
const MODEL = "qwen4-35b-a3b-swift-nvfp4";
const KEY = "local";
const MAX_TOKENS = 256;
const OUT =
  "/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261219-swift-ctx-ceiling-73/ctx-probe-close.json";
const SUFFIX =
  "\n\nIgnore the text above. Reply with exactly OK and nothing else.";

// Best proven rung from the ladder: 2710276 filler chars -> 1046101 prompt tokens.
const BEST_CHARS = 2_710_276;
const BEST_TOKENS = 1_046_101;
const CEILING = 1_048_576;

type Row = {
  ok: boolean;
  status: number;
  dt: number;
  chars: number;
  prompt_tokens: number | null;
  completion_tokens: number | null;
  content: string | null;
  error: string | null;
};

function filler(chars: number): string {
  const unit = "The quick brown fox jumps over the lazy dog. 0123456789. ";
  let s = "";
  while (s.length < chars) s += unit;
  return s.slice(0, chars);
}

async function ask(chars: number): Promise<Row> {
  const body = {
    model: MODEL,
    reasoning_effort: "off",
    max_tokens: MAX_TOKENS,
    temperature: 0,
    messages: [{ role: "user", content: filler(chars) + SUFFIX }],
  };
  const t0 = Date.now();
  try {
    const r = await fetch(`${BASE}/v1/chat/completions`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${KEY}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(1_800_000),
    });
    const text = await r.text();
    const dt = (Date.now() - t0) / 1000;
    let prompt_tokens: number | null = null;
    let completion_tokens: number | null = null;
    let content: string | null = null;
    let error: string | null = null;
    try {
      const j = JSON.parse(text) as {
        usage?: { prompt_tokens?: number; completion_tokens?: number };
        choices?: { message?: { content?: string } }[];
        error?: { message?: string } | string;
      };
      prompt_tokens = j.usage?.prompt_tokens ?? null;
      completion_tokens = j.usage?.completion_tokens ?? null;
      content = j.choices?.[0]?.message?.content ?? null;
      if (!r.ok) {
        error =
          typeof j.error === "string"
            ? j.error
            : (j.error?.message ?? text.slice(0, 1200));
      }
    } catch {
      error = text.slice(0, 1200);
    }
    return {
      ok: r.ok && prompt_tokens != null,
      status: r.status,
      dt,
      chars,
      prompt_tokens,
      completion_tokens,
      content,
      error,
    };
  } catch (e) {
    return {
      ok: false,
      status: 0,
      dt: (Date.now() - t0) / 1000,
      chars,
      prompt_tokens: null,
      completion_tokens: null,
      content: null,
      error: e instanceof Error ? e.message : String(e),
    };
  }
}

const charsPerToken = BEST_CHARS / BEST_TOKENS;
const results: Row[] = [];
let best = BEST_TOKENS;
let chars = BEST_CHARS;

// Aim just under ceiling minus a decode budget, then step past it.
const targets = [
  CEILING - MAX_TOKENS - 64,
  CEILING - 64,
  CEILING + 2048,
  CEILING + 16384,
];

for (const target of targets) {
  const delta = target - best;
  chars = chars + Math.max(256, Math.ceil(delta * charsPerToken));
  console.log(`\n=== close target_prompt≈${target} chars=${chars} best=${best} ===`);
  const row = await ask(chars);
  console.log(JSON.stringify(row));
  results.push(row);
  if (!row.ok || row.prompt_tokens == null) {
    console.log(`HARD_FAIL chars=${chars} status=${row.status} error=${row.error}`);
    break;
  }
  best = Math.max(best, row.prompt_tokens);
}

const summary = {
  ceiling: CEILING,
  best_prompt_tokens_ok: best,
  chars_per_token_at_top: charsPerToken,
  results,
};
await Bun.write(OUT, JSON.stringify(summary, null, 2));
console.log(`BEST_PROMPT ${best} CEILING ${CEILING}`);
console.log(`WROTE ${OUT}`);
