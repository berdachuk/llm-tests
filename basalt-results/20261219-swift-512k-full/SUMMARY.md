# SUMMARY — Swift-Qwen4 NVFP4 on `.73` at 512k

Дата: **2026-12-19** · `http://127.0.0.1:18098` · `qwen4-35b-a3b-swift-nvfp4`  
Bifrost: `basalt-73/qwen4-35b-a3b-swift-nvfp4`  
Engine: Basalt **0.9.0** (`current` → 0.5.0 не трогали)  
Config: `kv=int8`, `max-context=524288`, `expert-cache=6500`, `spec=8`, `vram-reserve-mib=700`, `max-running=1`, vision dynamic  
`.175` Strata не переключали.

Сравнение: Swift при **262144** — [`../20261218-swift-nvfp4-73/SUMMARY.md`](../20261218-swift-nvfp4-73/SUMMARY.md); RadixArk — [`../20261205-qwen4-nvfp4-73/SUMMARY.md`](../20261205-qwen4-nvfp4-73/SUMMARY.md).

## Итог

| Suite | RadixArk 262k | Swift 262k | Swift 512k |
|---|---|---|---|
| Smoke local / Bifrost | — | — | **OK** / **OK** |
| Context | best prompt 260467 | — | **523971** OK; prompt **528065** → 400 |
| Qualbench-50 | **48/50** | **49/50** | **47/50** |
| agentbench default local | 49p / 6f / 3s | — | **50p / 5f / 3s** |
| agentbench full local | 57p / 6f / 3s | — | **59p / 4f / 3s** |
| HumanEval | **0.933** (153/164) | — | **0.927** (152/164) · gen 215 s |
| MM smoke / mmmu / video | 100% / 78.3% / 60% | — | **100%** / **81.7%** / **73.3%** |
| LCB v5 clean | **0.650** (572/880) | **0.648** (570/880) | **0.617** (543/880) |

LCB на 512k ниже гейта spike (−2 pp от 0.650): **−3.3 pp** к RadixArk и **−3.1 pp** к Swift 262k. Один прогон, тот же протокол (`low`, `max_tokens=4096`), отдельный cache `Basalt-Swift-Qwen4-NVFP4-512k`.

Сырой qualbench **29/50** в расчёт не входит: java 0/10 и ts-angular 0/8 были harness (Maven offline без `spring-boot-starter-parent`, у Angular не было `node_modules`). После прогрева кэша и `npm ci` повтор дал **10/10** и **8/8**. HumanEval в основном прогоне не стартовал (`human-eval` не стоял в `.venv`); повтор после установки пакета — число в таблице.

## Context (live int8)

`reasoning_effort=off`, ответ `OK`. Prefill на потолке: 523971 tok / 75.0 s ≈ **6990 tok/s**.

| prompt tokens | result | prefill |
| ---: | --- | ---: |
| 130855 | 200 | 16.0 s |
| 262109 | 200 | 34.0 s |
| 393204 | 200 | 53.4 s |
| 471854 | 200 | 66.3 s |
| 519042 | 200 | 74.2 s |
| **523971** | **200** | **75.0 s** |
| 528065 | **400** `leaves no room to answer in the context (524288)` | 0.02 s |

Лог: `ctx-probe-512k.log`.

## Qualbench-50 (склейка)

Первый прогон: sql / mcp / security / long-context. Повтор: java + ts-angular. Стены разные, в одну цифру не складывать.

| Category | Pass | Fail |
|---|---|---|
| java-spring | **10/10** | |
| ts-angular | **8/8** | |
| sql-migrations | **5/6** | `02-unique-constraint-dupes` |
| mcp-tools | **8/8** | |
| security-review | **6/8** | `06-ssrf` (`finish_reason=length`), `07-broken-access-control` |
| long-context | **10/10** | до 150k |
| **Total** | **47/50** | |

На 262k security был 8/8, sql тоже 5/6, но упал другой таск (`03-rename-column-view`).

Отчёты: `qualbench/results/run-basalt-swift-nvfp4-512k-20261219-1436-…` и `…-512k-java-ts-20261219-1609-…`.

## agentbench

Локально сервер отдаёт `context_length` / `meta.n_ctx` = 524288 и не отдаёт `max_model_len`. Тест `test_models_endpoint_reports_full_context` из‑за этого падает.

| Mode | Result | Fails besides `max_model_len` |
|---|---|---|
| default local | 50p / 5f / 3s | think-off уходит в reasoning; модель не вызвала единственный tool; `tool_choice=required` не форсирует вызов; grep-результат со словом error снова вызвал tool |
| full local | 59p / 4f / 3s | think-off; `tool_choice=required`; concurrency: модель отказалась повторять `MANGO-GAMMA` («prompt injection»), тест записал это как cross-talk |
| default Bifrost | 43p / 12f / 3s | те же model-fails + Anthropic `/v1/messages` **405** на шлюзе |
| full Bifrost | 47p / 16f / 3s | плюс bugfix-loop без финального summary и OpenAI round-trip без tool call; Anthropic large-context тоже 405 |

План заранее ждал 405 на Anthropic через Bifrost. Так и вышло.

## HumanEval

**pass@1 = 0.927** (152/164) · generation 214.7 s · wall 260 s · `reasoning_effort=low`  
Артефакты: `/mnt/nvme1n1p1/llm-tests-data/publicbench/basalt-swift-nvfp4-512k-humaneval/`  
12 fail: HumanEval/32, 64, 75, 93, 107, 118, 120, 127, 136, 145, 147, 163. Сбоев генерации в samples нет.

## LiveCodeBench release_v5

**0.617** (543/880) · generation 1:13:14 + eval ~2:17 · от старта LCB до следующего suite ~77 мин.

| | easy | medium | hard |
|---|---|---|---|
| Swift 512k | 261/279 · **93.5%** | 206/331 · **62.2%** | 76/270 · **28.1%** |
| Swift 262k | 260/279 · 93.2% | 221/331 · 66.8% | 89/270 · 33.0% |
| RadixArk | 91.8% | 70.4% | 30.7% |

Просадка на medium и hard. Easy на месте.

Поздний прогон с тем же стендом и cap **32768**: [`../20261219-swift-xhigh-effort/SUMMARY.md`](../20261219-swift-xhigh-effort/SUMMARY.md). Цифры 0.927 и 0.617 выше остаются результатом low на коротком cap. На cap 32768 HumanEval high дал 0.976, LCB xhigh дал 0.741. Эти числа не подменяют таблицу этого suite.

## Multimodal

| Suite | Swift 512k | RadixArk |
|---|---|---|
| smoke | **100%** (16) | 100% |
| mmmu-subset | **81.7%** (60) | 78.3% |
| video | **73.3%** (15) | 60% |

## Smoke

Local fib, `effort=off`: код верный. Первый запрос холодный (prompt 42 tok за 24 s, decode 62 tok за 0.47 s) — это не замер скорости стенда.  
Bifrost: content `OK`, provider `basalt-73`, upstream 631 ms.

## Output and decode speed

Output is a separate budget from the 512k window. The serve keeps
`context - 8 - prompt` tokens for the reply. Full **65536** output fits only
while the prompt is at most **458744**. OpenCode for this model is set to that
pair: input 458744, output 65536.

The suites now take that cap as a parameter. Local `run-full.sh` sets
`AGENTBENCH_MIN_OUTPUT_TOKENS=65536` and `QUALBENCH_OUTPUT_TOKENS=65536`.
The check asks for 65536, reads the accepted cap from `/slots`, and cancels
the stream. Bifrost does not expose `/slots`, so the agentbench floor stays
on the direct URL. Live recheck on 2026-12-19: asked 65536, slot accepted
**65536** at prompt 39.

Decode speed is the serve-log `t/s` on completed replies (`end=stop|length`)
since this process loaded `ctx=524288`. It is generation rate, not wall time
with prefill. Sample: 1488 replies, 1,212,351 generated tokens.

| slice | n | token-weighted | median reply | max |
|---|---:|---:|---:|---:|
| all completed | 1488 | **264.0** | 288.1 | **472.2** |
| reply ≥ 32 tok | 1362 | **264.0** | 295.8 | **472.2** |
| prompt ≥ 64k | 25 | **161.0** | 147.4 | **199.6** |
| prompt ≥ 64k and reply ≥ 32 tok | 16 | **161.3** | 154.7 | **199.6** |

Max completed reply is 472.2 tok/s (prompt 330, 363 generated). Cancelled
probes reached 478 tok/s and are not counted as chat answers. The slowest
reply of at least 32 tokens was 71.6 tok/s. OpenCode has no saved chat for
`qwen4-35b-a3b-swift-nvfp4`, so these rates are the live `:18098` session,
mostly the suite.

## Keep

Стенд `.73` остаётся Swift, окно **524288** достижимо. Качество codegen в этом suite ниже прогона 262k: LCB 0.617, qualbench 47/50. Для сравнения с spike смотреть оба отчёта, не подменять 262k цифры. Отдельная проверка effort на cap 32768 лежит в [`../20261219-swift-xhigh-effort/SUMMARY.md`](../20261219-swift-xhigh-effort/SUMMARY.md): HumanEval high 0.976, LCB xhigh 0.741. OpenCode и serve этим прогоном не менялись.
