# qualbench run: strata-iq3s-looped-longctx-20261202

- Server: `http://192.168.0.175:8080`
- Model: `qwen3.8-flash-next-iq3_s`
- Selected categories: `long-context`
- Suite commit: `0353edfe7d1d49555f9f065b6588cae28f63a127`
- Suite git dirty: `True`
- Preflight: requested model present in `/v1/models`
- Advertised context length: `262144`
- Notes: Dedicated long-context retake after tiktoken fix
- Started: 2026-12-02T17:29:46.540159+00:00
- Finished: 2026-12-02T17:30:38.009968+00:00
- Total wall time: 51.5s
- **Total: 10/10 passed**

| Category | Pass | Total | Wall (s) |
|---|---|---|---|
| long-context | 10 | 10 | 51.5 |

## Task-level detail

### long-context (10/10)
- [PASS] 01-8k-pos10 (4.0s)
- [PASS] 02-8k-pos50 (3.7s)
- [PASS] 03-8k-pos90 (3.6s)
- [PASS] 04-64k-pos10 (3.6s)
- [PASS] 05-64k-pos50 (4.9s)
- [PASS] 06-64k-pos90 (4.4s)
- [PASS] 07-150k-pos10 (5.5s)
- [PASS] 08-150k-pos50 (6.8s)
- [PASS] 09-distractor-64k (5.7s)
- [PASS] 10-distractor-150k (8.5s)
