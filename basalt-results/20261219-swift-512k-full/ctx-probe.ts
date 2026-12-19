// Live int8 ceiling probe at the coding stand. Auth required. reasoning off.
const BASE = "http://127.0.0.1:18098";
const MODEL = "qwen4-35b-a3b-swift-nvfp4";
const KEY = (await Bun.file("/home/berdachuk/.config/opencode/secrets/basalt-local.token").text()).trim();
const MAX_TOKENS = 256;
const OUT = "/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261219-swift-512k-full/ctx-probe-512k.json";
const SUFFIX = "\n\nIgnore the text above. Reply with exactly OK and nothing else.";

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
  const t0 = Date.now();
  try {
    const r = await fetch(`${BASE}/v1/chat/completions`, {
      method: "POST",
      headers: { Authorization: `Bearer ${KEY}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model: MODEL,
        reasoning_effort: "off",
        max_tokens: MAX_TOKENS,
        temperature: 0,
        messages: [{ role: "user", content: filler(chars) + SUFFIX }],
      }),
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
      if (!r.ok) error = typeof j.error === "string" ? j.error : (j.error?.message ?? text.slice(0, 800));
    } catch {
      error = text.slice(0, 800);
    }
    return { ok: r.ok && prompt_tokens != null, status: r.status, dt, chars, prompt_tokens, completion_tokens, content, error };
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

const stRes = await fetch(`${BASE}/v1/status`, { headers: { Authorization: `Bearer ${KEY}` } });
if (!stRes.ok) throw new Error(`status ${stRes.status}`);
const st = (await stRes.json()) as { context?: { elastic_kv_ceiling?: number; max_positions?: number } };
const ceiling = st.context?.elastic_kv_ceiling ?? st.context?.max_positions;
if (ceiling !== 524288) throw new Error(`expected ceiling 524288, got ${JSON.stringify(st.context)}`);
console.log(`CEILING ${ceiling}`);

const cal = await ask(40_000);
console.log(`CAL ${JSON.stringify(cal)}`);
if (!cal.ok || !cal.prompt_tokens) throw new Error(`calibration failed: ${cal.error}`);
let charsPerToken = 40_000 / cal.prompt_tokens;
const results: Row[] = [cal];
let best = cal.prompt_tokens;
let bestChars = 40_000;

const aims = [131072, 262144, 393216, 471859, 498073, 519045, ceiling - 2048];
for (const aim of aims) {
  const chars = Math.floor(aim * charsPerToken);
  console.log(`\n=== aim≈${aim} chars=${chars} ===`);
  const row = await ask(chars);
  console.log(JSON.stringify(row));
  results.push(row);
  if (!row.ok || row.prompt_tokens == null) {
    console.log(`HARD_FAIL aim=${aim} error=${row.error}`);
    break;
  }
  if (row.prompt_tokens > best) {
    best = row.prompt_tokens;
    bestChars = chars;
    charsPerToken = chars / row.prompt_tokens;
  }
}

if (results.at(-1)?.ok && best < ceiling - 512) {
  const target = ceiling - 320;
  const chars = bestChars + Math.ceil((target - best) * charsPerToken);
  console.log(`\n=== close target≈${target} chars=${chars} best=${best} ===`);
  const row = await ask(chars);
  console.log(JSON.stringify(row));
  results.push(row);
  if (row.ok && row.prompt_tokens != null && row.prompt_tokens > best) {
    best = row.prompt_tokens;
    bestChars = chars;
    charsPerToken = bestChars / best;
  }
}

const overChars = bestChars + Math.ceil(4096 * charsPerToken);
console.log(`\n=== overshoot chars=${overChars} ===`);
const over = await ask(overChars);
console.log(JSON.stringify(over));
results.push(over);

const summary = { ceiling, best_prompt_tokens_ok: best, overshoot_ok: over.ok, results };
await Bun.write(OUT, JSON.stringify(summary, null, 2));
console.log(`BEST_PROMPT ${best} CEILING ${ceiling} OVERSHOOT_OK ${over.ok}`);
console.log(`WROTE ${OUT}`);
if (over.ok) {
  console.log("OVERSHOOT_UNEXPECTED");
  process.exit(2);
}
