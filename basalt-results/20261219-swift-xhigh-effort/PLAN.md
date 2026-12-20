# PLAN — Swift effort check on `.73`

Results: [`SUMMARY.md`](SUMMARY.md). HumanEval best at high, 0.976. LCB best at xhigh, 0.741, four problems ahead of high.

Question: on this NVFP4 Basalt stand, does `xhigh` beat `low` and `high` once the reply cap is far above 4096?

Published 512k scores used `reasoning_effort=low`. HumanEval used the harness default `max_tokens=2048`. LiveCodeBench used `max_tokens=4096`. The 12-task HumanEval slice used `max_tokens=2048`. Those runs cannot answer the card's `xhigh` claim.

## Protocol

Stand stays as it is: `qwen4-35b-a3b-swift-nvfp4`, Basalt 0.9.0, ctx 524288, one slot. `.175` is not touched. OpenCode is not switched.

Same local sampling as the published runs:

- HumanEval: `temperature=0`, full 164
- LiveCodeBench `release_v5`: `temperature=0.2`, `n=1`, `--evaluate`

Changed on purpose:

- reply cap **32768** on both suites. That is the vendor LiveCodeBench cap, and it is far above 4096 and 2048.
- efforts **low**, **high**, **xhigh**, same cap, so a score change is not just the larger budget.
- LiveCodeBench `--openai_timeout 600`. The runner default is 90 s, which is shorter than a 32768-token reply.

This is not the vendor protocol. The card used BF16, vLLM, `temperature=1.0`, and five seeds. These scores stay comparable with our own 512k runs only after the cap difference is stated.

## Order

GPU slot is 1. Suites run one after another. A failed suite stops the pipeline.

1. Smoke `xhigh` on `:18098`. The request must succeed, and the reply must contain reasoning.
2. HumanEval at low, high, xhigh, `max_tokens=32768`
3. LiveCodeBench at low, high, xhigh, `max_tokens=32768`, new save names

## Out of scope

Qualbench, agentbench, multimodal, Bifrost, context ladder, changing the serve config.
