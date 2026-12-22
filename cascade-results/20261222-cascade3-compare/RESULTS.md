# Cascade-3 compare retest — 2026-12-22

Окно: Qwen4 на `.175:8080` остановлен и `disabled`. Cascade FiskQ Q5_0
на `http://192.168.0.175:18080`, alias `nemotron-cascade-3`, ctx 262144,
`CUDA_VISIBLE_DEVICES=0`, без API key. Профиль `LLM_TEST_PROFILE=compare`,
`LLM_TEST_THINK=default`, engine `llama.cpp`. GPU1 sidecar не трогали.

Legacy-колонка прошлого окна не переписывается: qualbench после java-retry
35/50, HumanEval 0.732, LCB v5 0.336. Эти цифры рядом с compare не ставить.
Qwen4 на том же compare-профиле целиком не перегонялся, поэтому новую
цифру Cascade рядом со старым Qwen4 0.586 тоже не публиковать.

`truncated` — отдельная корзина. Это не «неверный SQL» и не «needle не найден».

## Уже снято

| Кусок | Compare 8192, если не сказано иное | Можно как quality? |
|---|---|---|
| preflight | PASS, `llama.cpp`, ctx 262144 | стенд |
| smoke | PASS, 541 tok, ~196.8 tok/s, budget 2048 | скорость да |
| java `09-request-id-generator` | PASS, 23.9s, completion 4268, `stop` | да, legacy truncation ушла |
| sql `04-non-idempotent-migration` | `truncated`, content 0, reasoning ~30k | нет |
| sql `06-bad-backfill-update` | `truncated`, content начался и оборвался | нет |
| long-context | **3/10**: PASS `03`, `04`, `06`; остальные 7 `truncated` | нет |
| HumanEval full | pass@1 **0.915** (150/164), truncated 8, empty 0, wall 1446s | почти: 8 ответов не дошли до кода |
| LCB medium gate | 3/3 `truncated` на 8192: `1883_B`, `1883_C`, `2730` | нет |
| LCB v5 full | идёт, save `Cascade3-Q5-compare-20261222` | score не публиковать, пока прогон не закончен и пока доля `truncated` не посчитана |

HumanEval legacy был 0.732 при лимите 2048. На 8192 pass@1 вырос до 0.915,
то есть старый HE частично упирался в бюджет. 8 задач всё ещё `finish_reason=length`
с пустым `content`.

План требовал: если префлайт compare снова даёт `length` без кода/needle,
лимит мал и score не публиковать. Long-context 8k и 3 LCB medium этот гейт
не прошли. Потолок 8192 для Cascade thinking на этих задачах недостаточен.
Лимит только для Cascade не поднимался.

ts `03-shopping-cart` и sql `02-unique-constraint-dupes` в этом окне не
перегонялись: это уже валидный model fail.

## LCB runner

`publicbench/run_lcb.sh` передаёт в `--model` served id. У LiveCodeBench
этот id должен быть ключом `LanguageModelStore`; для Cascade рабочий ключ
по-прежнему `qwen3.8-flash-next-iq3_s`, а served id задаётся `OPENAI_MODEL`.

Локальный `oai_runner.py` при пустом `content` подставляет
`reasoning_content`. На этот compare-прогон подстановка снята: `length`
пишется пустым кодом, `finish_reason` пишется в `lcb-finish.jsonl`. После
прогона локальный runner возвращается как был.

## Ещё не сделано

- дождаться LCB v5 и посчитать pass / truncated;
- вернуть локальный LCB runner;
- остановить llama-server по pidfile и поднять
  `strata-qwen4-ud-q4_k_xl-8080`;
- проверить health `qwen4-35b-a3b-ud-q4_k_xl` и GPU1.
