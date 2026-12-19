# PLAN — full picture, Swift `.73` at 512k

Results: [`SUMMARY.md`](SUMMARY.md). Reconstructed qualbench **47/50** (raw 29/50 discarded as harness). LCB **0.617**.

Live stand: `qwen4-35b-a3b-swift-nvfp4`, Basalt 0.9.0, `kv=int8`, `max-context=524288`, `expert-cache=6500`, `max-running=1`, API key required.

Prior Swift numbers were measured at **262144**. This run repeats the coding gates on the current ceiling and adds the suites the RadixArk baseline had and Swift did not.

## Order

GPU slot is 1, so the suites run one after another. A failed suite is logged and the next one still starts.

1. Smoke: local `:18098` and Bifrost `basalt-73/qwen4-35b-a3b-swift-nvfp4`
2. Context ladder on live int8 up to 524288, then one prompt past the window
3. Qualbench-50
4. agentbench default, then full (`--run-slow --run-concurrency`)
5. HumanEval
6. Multimodal: smoke, mmmu-subset, video
7. LCB v5 clean, new save name `Basalt-Swift-Qwen4-NVFP4-512k`, `LCB_REASONING_EFFORT=low`, `--max_tokens 4096`
8. agentbench default and full through Bifrost

## Protocol notes

- Baseline comparison: RadixArk `.73` `20261205` and Swift 262k `20261218`.
- agentbench: `AGENTBENCH_CONTEXT_WINDOW=524288`, `AGENTBENCH_MAX_RUNNING_REQUESTS=1`, timeout 900s. The server admits one request.
- LCB does not reuse the 262k cache.
- Bifrost agentbench is expected to fail Anthropic `/v1/messages` if the gateway still returns 405. That result stays in the log.

## Out of scope

`.175` Strata, changing the 512k serve config, 1M `nvfp4` re-probe.
