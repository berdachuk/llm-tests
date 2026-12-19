# .73 Swift context ceiling — 2026-12-19

Host: berdachuk-pc, RTX 5060 Ti 16 GB, Basalt 0.9.0, pack Swift-Qwen4-35B-A3B-NVFP4.

## Measured

Probe serve: `kv=nvfp4`, `max-context=1048576`, expert-cache 6500, spec 8, vram-reserve 700, ple-io direct, max-running 1.

`/v1/status` and start log: `native=1048576`, `max_positions=1048576`, `elastic_kv_ceiling=1048576`, `kv 0.1/7.2GiB cuda0 elastic slots=1 ceiling=1048576`.

Cold prompt, `reasoning_effort=off`, `max_tokens=256`:

| prompt tokens | result | prefill |
| ---: | --- | ---: |
| 261683 | 200 | 30.1 s |
| 523328 | 200 | 71.2 s |
| 784973 | 200 | 122.4 s, 6448 tok/s |
| 941954 | 200 | 153.0 s |
| 994287 | 200 | 167.4 s |
| 1025683 | 200 | 182.5 s |
| 1044576 | 200 | 192.7 s |
| 1046101 | 200 | 192.1 s |
| 1048257 | 200 | 200.6 s |
| **1048516** | **200**, completion 2, content OK | **197.7 s, 5304 tok/s** |
| 1050627 | **400** `leaves no room to answer in the context (1048576)` | rejected in 0.03 s |

Best proven prompt: **1,048,516**. First hard fail: prompt **1,050,627**. Advertised ceiling **1,048,576** is reachable.

## Plan only (not laddered)

Free-GPU `--gpu-plan` before the probe: int8 `largest_context.starts=885760`, nvfp4 `starts=1048576`. int8 `--max-context 1048576` verdict `no` (KV leaves 0 expert slots, a token needs 320). На момент пробы coding stand ещё был int8 / 262144. В тот же день default подняли до 524288; лестница 512k — [`../20261219-swift-512k-full/SUMMARY.md`](../20261219-swift-512k-full/SUMMARY.md).

## Restore

Probe serve stopped. First two coding restarts failed: `--expert-cache 6500: only 6499 fit`, then `only 6494 fit`. A later retry of the unchanged coding config started. Live `/v1/status` then: `kv=int8`, `native=max_positions=elastic_kv_ceiling=262144`, VRAM 15355 MiB. Coding JSON на этом шаге ещё не меняли.
