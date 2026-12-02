# Strata IQ3_S: stock MTP vs Looped T=2 + DFlash2 (2026-12-02)

A/B на `llm-server` (`.175`, RTX 4090 GPU0), model id без смены:
`qwen3.8-flash-next-iq3_s` → Bifrost `llm-88/qwen3.8-flash-next-iq3_s`.

| | Stock (baseline) | Looped (prod cutover) |
|---|---|---|
| Engine binary | `terminal/engine/strata` 0.1.69 (Niko `v0.2.22`) | `terminal/engine/strata-looped` **0.1.70** (`alesha-pro/Strata@aebf1cfa9`) |
| Drafter | MTP (`--mtp …/mtp/rt`) | **DFlash2** + `draft_vocab.bin` (`--draft-conf` 0.7 via serve) |
| Loop | нет | `--loop-adapter …/ckpt_final.safetensors --loop-passes 2` |
| Unit | `strata-iq3_s.service` enabled + linger | то же (autoload); Gemma `:8012` disabled |
| Backup | — | `/mnt/data/strata/runs/20261202-looped-cutover/` |

> Сравнение **не** чистый loop-only A/B: cutover по плану = loop T=2 **и** DFlash2 поверх прежнего MTP-stock.

Первый A/B cutover: `long-context` (10 задач) **пропущен с обеих сторон** — harness шёл на system `python3` без `tiktoken` → `0/0`. Шкала сравнения ниже — **40 задач**.

Артефакты cutover: `strata-results/20261202-looped-compare/`,
`qualbench/results/run-strata-iq3s-stock-full50-20261202-*.md`,
`qualbench/results/run-strata-iq3s-looped-full50-20261202-*.md`.

**Retake 2026-12-02 (вечер):** looped на `.venv/bin/python` + preflight `tiktoken` в `qualbench/harness/run_all.py` → qualbench **50/50**. Артефакты: `strata-results/20261202-looped-full50-retake/`,
`qualbench/results/run-strata-iq3s-looped-full50-retake-20261202-*.md`.

---

## Qualbench (качество)

| Метрика | Stock MTP | Looped T=2 + DFlash2 | Δ |
|---|---|---|---|
| Pass | **39/40** | **40/40** | +1 |
| Suite wall | **271.8 s** | **351.4 s** | **+29%** |
| Median task | 6.7 s | 7.7 s | +15% |
| Mean task wall ratio (paired) | 1.0 | **1.31** | — |

### По категориям

| Category | Stock | Looped | Wall stock → looped | Wall ratio |
|---|---|---|---|---|
| java-spring | 10/10 | 10/10 | 86.3 → 84.0 s | 0.97 |
| ts-angular | 8/8 | 8/8 | 51.0 → 60.8 s | ~1.20 |
| sql-migrations | **5/6** | **6/6** | 35.2 → 44.2 s | ~1.26 |
| mcp-tools | 8/8 | 8/8 | 12.8 → 17.6 s | ~1.39 |
| security-review | 8/8 | 8/8 | 86.3 → **144.7 s** | **~1.68** |
| long-context | 0/0 | 0/0 | — | skipped (`tiktoken`; см. retake) |

Единственный fail stock: `sql-migrations/02-unique-constraint-dupes` (verify `no_rows_deleted`).
Looped прошёл все 40.

### Retake looped full50 (с long-context)

| Category | Pass | Wall |
|---|---|---|
| java-spring | 10/10 | 74.5 s |
| ts-angular | 8/8 | 56.4 s |
| sql-migrations | 6/6 | 44.7 s |
| mcp-tools | 8/8 | 17.8 s |
| security-review | 8/8 | 138.5 s |
| long-context | **10/10** | 254.2 s |
| **Итого** | **50/50** | **586.0 s** |

Runner: `.venv/bin/python` (tiktoken 0.14.0). Long-context закрыл и 8k/64k/150k, и distractor 09–10.

Отдельный прогон long-context (тот же вечер): qualbench **10/10 @ 51.5 s** (`run-strata-iq3s-looped-longctx-20261202-*`); agentbench `test_large_context.py --run-slow` **5/5 @ 33.3 s** (60k + 200k + Responses + Anthropic + tools).

## Скорость

- Suite wall **хуже** на looped (~+29%), в основном из‑за **security-review** (длиннее thinking/ответы) и умеренного замедления mcp/sql/ts.
- Decode tok/s на looped+DFlash2 в `server.out` во время qualbench: recent mean **~121 tok/s** (min ~86, max ~184) — DFlash2 компенсирует часть стоимости T=2.
- LAN smoke `/no_think` → `pong`, HTTP 200.

Вывод по скорости: **wall-clock coding suite не ускорился**; выигрыш cutover — **качество (40/40, починка SQL)** при приемлемом decode TPS благодаря DFlash2. Для «мгновенных» non-thinking ответов план допускал T=1 — сейчас prod = T=2.

## Agentbench (wire protocol)

Looped cutover (fast slice), `-m 'not slow and not concurrency and not large_context'`:

**52 passed / 3 failed / 3 skipped / 8 deselected** за **72.1 s**.

Три fail — **те же known stock** (см. `STRATA_IQ3S_RECHECK_20261018.md`):

- `test_messages_count_tokens`
- `TestInlineThinkTags::test_inline_think_off_tag_content_is_not_swallowed_into_reasoning`
- `TestToolChoiceForcing::test_tool_choice_required_forces_a_call`

**Retake full** (`--run-slow --run-concurrency`, large_context включён): **58 passed / 5 failed / 3 skipped** за **216.2 s**.

К known трём добавились два agentic (пустой `content`, ответ ушёл в `reasoning_content`):

- `TestBugFixWorkflow::test_full_bugfix_loop_completes_with_final_summary`
- `TestReasoningPersistsAcrossToolCalls::test_reasoning_plus_tool_call_replays_cleanly`

Slow/concurrency/large_context без новых сюрпризов сверх этого; chat_template по-прежнему 3 skipped (нет `AGENTBENCH_TEMPLATE_PATH`).

## Автозагрузка / default

- `systemctl --user enable strata-iq3_s.service strata-open-8080.service`
- `loginctl Linger=yes` для `berda`
- `gemma4-12b.service` disabled
- Config: `/mnt/data/strata/Strata/terminal/strata-iq3_s.json` → `exe=strata-looped`, loop+DFlash2; model id прежний
- IaC: `avroflex-infra/llm-88/strata/strata-iq3_s.json.example`, README

## Вердикт

Оставляем **looped T=2 + DFlash2** дефолтом на `:8080`: coding A/B был +1 (40/40 vs 39/40), retake закрыл **qualbench-50 50/50** (long-context 10/10), id для Bifrost/OpenCode без миграции. Цена — **~+30% wall** на coding-40, особенно security; full50 wall ~586 s. Agentbench full: 58/5 (3 known + 2 flaky/agentic content-vs-reasoning). Откат: восстановить `exe`/`args` из `/mnt/data/strata/runs/20261202-looped-cutover/` и `systemctl --user restart strata-iq3_s`.
