# qualbench run: strata-iq3s-stock-mcp-smoke-20261202

- Server: `http://192.168.0.175:8080`
- Model: `qwen3.8-flash-next-iq3_s`
- Selected categories: `mcp-tools`
- Suite commit: `0353edfe7d1d49555f9f065b6588cae28f63a127`
- Suite git dirty: `True`
- Preflight: requested model present in `/v1/models`
- Advertised context length: `262144`
- Started: 2026-12-02T16:39:39.267546+00:00
- Finished: 2026-12-02T16:39:59.066186+00:00
- Total wall time: 19.8s
- **Total: 8/8 passed**

| Category | Pass | Total | Wall (s) |
|---|---|---|---|
| mcp-tools | 8 | 8 | 19.8 |

## Task-level detail

### mcp-tools (8/8)
- [PASS] 01-single-tool-required-args (7.4s)
- [PASS] 02-enum-selection (2.0s)
- [PASS] 03-numeric-coercion (1.6s)
- [PASS] 04-nested-object-args (2.1s)
- [PASS] 05-tool-disambiguation (1.6s)
- [PASS] 06-missing-info-no-premature-call (1.5s)
- [PASS] 07-multi-step-context-carry (1.4s)
- [PASS] 08-array-argument (2.0s)
