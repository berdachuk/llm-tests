// Cold context ceiling probe. reasoning off, max_tokens=256, one request at a time.
const BASE = "http://127.0.0.1:18098";
const MODEL = "qwen4-35b-a3b-swift-nvfp4";
const KEY = "local";
const MAX_TOKENS = 256;
const OUT = "/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261219-swift-ctx-ceiling-73/ctx-probe-1m.json";

type Status = {
  context?: { native?: number; max_positions?: number; elastic_kv_ceiling?: number | null };
  context_length?: number;
};

type Row = {
  ok: boolean;
  status: number;
  dt: number;
  chars: number;
  aim: number;
  prompt_tokens: number | null;
  completion_tokens: number | null;
  content: string | null;
  error: string | null;
};

async function status(): Promise<Status> {
  const r = await fetch(`${BASE}/v1/status`, { headers: { Authorization: `Bearer ${KEY}` } });
  if (!r.ok) throw new Error(`status ${r.status}`);
  return (await r.json()) as Status;
}

function filler(chars: number): string {
  const unit = "The quick brown fox jumps over the lazy dog. 0123456789. ";
  let s = "";
  while (s.length < chars) s += unit;
  return s.slice(0, chars);
}

async function ask(chars: number, aim: number): Promise<Row> {
  const body = {
    model: MODEL,
    reasoning_effort: "off",
    max_tokens: MAX_TOKENS,
    temperature: 0,
    messages: [
      {
        role: "user",
        content:
          filler(chars) +
          "\n\nIgnore the text above. Reply with exactly OK and nothing else.",
      },
    ],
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
            : (j.error?.message ?? text.slice(0, 800));
      }
    } catch {
      error = text.slice(0, 800);
    }
    return {
      ok: r.ok && prompt_tokens != null,
      status: r.status,
      dt,
      chars,
      aim,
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
      aim,
      prompt_tokens: null,
      completion_tokens: null,
      content: null,
      error: e instanceof Error ? e.message : String(e),
    };
  }
}

function log(line: string) {
  console.log(line);
}

const st = await status();
const ceiling = st.context?.elastic_kv_ceiling ?? st.context?.max_positions ?? st.context_length;
if (!ceiling || ceiling < 1024) throw new Error(`bad ceiling ${JSON.stringify(st.context)}`);
log(`CEILING ${ceiling} status_ctx ${JSON.stringify(st.context)}`);

const calChars = 40_000;
const cal = await ask(calChars, 0);
log(`CAL ${JSON.stringify(cal)}`);
if (!cal.ok || !cal.prompt_tokens) throw new Error(`calibration failed: ${cal.error}`);
const charsPerToken = calChars / cal.prompt_tokens;
log(`chars_per_token=${charsPerToken.toFixed(3)}`);

const results: Row[] = [cal];
let best = cal.prompt_tokens;

const aims = [
  Math.floor(ceiling * 0.25),
  Math.floor(ceiling * 0.5),
  Math.floor(ceiling * 0.75),
  Math.floor(ceiling * 0.9),
  Math.floor(ceiling * 0.95),
  Math.floor(ceiling * 0.98),
  ceiling - 2048,
  ceiling - 512,
].filter((n, i, a) => n > best! + 1000 && a.indexOf(n) === i);

for (const aim of aims) {
  const chars = Math.floor(aim * charsPerToken);
  log(`\n=== aim_prompt_tokens≈${aim} chars=${chars} ===`);
  const row = await ask(chars, aim);
  log(JSON.stringify(row));
  results.push(row);
  if (!row.ok || row.prompt_tokens == null) {
    log(`HARD_FAIL aim=${aim} status=${row.status} error=${row.error}`);
    break;
  }
  best = Math.max(best, row.prompt_tokens);
}

// If the last successful prompt is short of the ceiling by more than 2k tokens,
// binary-search the remaining gap once, still stopping at the first hard fail.
let lo = best;
let hi = ceiling - MAX_TOKENS;
while (results.at(-1)?.ok && hi - lo > 1500) {
  const aim = Math.floor((lo + hi) / 2);
  const chars = Math.floor(aim * charsPerToken);
  log(`\n=== bisect aim=${aim} chars=${chars} lo=${lo} hi=${hi} ===`);
  const row = await ask(chars, aim);
  log(JSON.stringify(row));
  results.push(row);
  if (!row.ok || row.prompt_tokens == null) {
    hi = aim;
    log(`HARD_FAIL aim=${aim} status=${row.status} error=${row.error}`);
    break;
  }
  lo = row.prompt_tokens;
  best = Math.max(best, row.prompt_tokens);
}

const summary = {
  ceiling,
  max_tokens: MAX_TOKENS,
  best_prompt_tokens_ok: best,
  chars_per_token: charsPerToken,
  status_context: st.context,
  results,
};
await Bun.write(OUT, JSON.stringify(summary, null, 2));
log(`BEST_PROMPT ${best} CEILING ${ceiling}`);
log(`WROTE ${OUT}`);
if (!results.at(-1)?.ok && best < ceiling - 4096) {
  // ceiling not reached; still a completed measurement
  process.exit(0);
}
