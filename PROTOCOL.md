# Test protocol

One request/response contract for every model. Do not special-case a
checkpoint. Profiles live in [`protocol.py`](protocol.py).

| Variable | Values | Default |
|---|---|---|
| `LLM_TEST_PROFILE` | `legacy`, `compare` | `compare` |
| `LLM_TEST_THINK` | `default`, `off` | `default` |
| `LLM_TEST_ENGINE` | `llama.cpp`, `strata` | detected from `/v1/models` |

## Profiles

| Kind | legacy | compare |
|---|---|---|
| smoke | 256 | 2048 |
| agentbench basic / generous | 300 / 400 | 2048 / 2048 |
| qualbench mcp | 1024 | 8192 |
| qualbench long-context | 3000 | 8192 |
| qualbench java / sql | 4000 | 8192 |
| qualbench ts | 6000 | 8192 |
| qualbench security | 8192 | 8192 |
| HumanEval | 2048 | 8192 |
| LiveCodeBench | 2000, timeout 90s | 8192, timeout 300s |

`legacy` reproduces old `.175` tables. `compare` is the budget used for a
new model and for a baseline rerun. Do not put a compare score next to an
old legacy number.

## Answer extraction

- Gradable text is `content`.
- `finish_reason=length` is `truncated`, not a wrong SQL/needle/code answer.
- Raw `reasoning_content` is not graded as code, SQL, or a needle.
- Security review may use finished reasoning only when `content` is empty
  and the reply did not hit the length cap.

## Thinking

- `think=default` keeps the model template. Strata/Basalt also get
  `reasoning_effort=low`, matching the windows that already used it.
  llama.cpp gets no effort field: `low` does not reduce its thinking.
- `think=off` maps to `reasoning_effort=none` on llama.cpp and `off` on
  Strata. Unknown values fail the run.

## Context

`/v1/models` is read in this order: `max_model_len`, `meta.n_ctx`,
`context_length`. Missing context fails preflight. It is not treated as 0.

## Agentbench

Tests marked `server` are the engine contract: advertised context,
Anthropic missing `max_tokens`, `tool_choice=required`, inline think tag.
The summary prints model pass/fail separately from server-contract
pass/fail. Model comparison uses the model line only.

## Before a scored run

```bash
.venv/bin/python preflight.py --url "$AGENTBENCH_URL" --model "$AGENTBENCH_MODEL"
.venv/bin/python smoke.py --url "$AGENTBENCH_URL" --model "$AGENTBENCH_MODEL"
```

Preflight checks the venv, `qualbench-pg` on `127.0.0.1:15432`, JDK 21 plus
offline Maven compile, ts `node_modules`, the advertised model/context, and
a `think=off` pong. A failed preflight means the run did not happen.

HumanEval: `publicbench/humaneval_openai.py`.
LiveCodeBench: `publicbench/run_lcb.sh`.

`run_lcb.sh` passes `OPENAI_MODEL` to `--model`. LiveCodeBench accepts that
flag only when the id is a `LanguageModelStore` key. If the served id is
not in the store, keep the store alias in `--model` and set the served id
in `OPENAI_MODEL`. The local runner may copy empty `content` from
`reasoning_content`; a compare score must not grade that fallback, and
`finish_reason=length` stays `truncated`.

8192 is the compare starting budget. If the compare gate still ends in
`length` with no code or needle, do not publish the score.

A paused LCB run resumes from `output/<LCB_SAVE_NAME>/generations.jsonl`
when the same save name, `max_tokens`, temperature, served model, and
profile are reused. A truncated empty answer stays finished and is not
generated again. Changing the reply budget requires a new save name.
An incomplete journal does not publish pass@1.

Known model fails stay model fails: ts `03-shopping-cart` and sql
`02-unique-constraint-dupes`.
