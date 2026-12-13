# qualbench run: qwen4-q4kxl-mlfix-loop-mm-202612132055-mm-smoke

- Server: `http://192.168.0.175:8080`
- Model: `qwen4-35b-a3b-ud-q4_k_xl`
- Selected categories: `multimodal`
- Suite commit: `f6f7277d090bf74d108a17f1935c8d5ae182a298`
- Suite git dirty: `True`
- Preflight: requested model present in `/v1/models`
- Advertised context length: `262144`
- Started: 2026-12-13T17:55:22.278446+00:00
- Finished: 2026-12-13T17:55:39.581236+00:00
- Total wall time: 17.3s
- **Total: 4/4 passed**

| Category | Pass | Total | Wall (s) |
|---|---|---|---|
| multimodal | 4 | 4 | 17.3 |

## Task-level detail

### multimodal (4/4)
- [PASS] charts (9.3s)
- [PASS] ocr (1.7s)
- [PASS] counting (4.4s)
- [PASS] spatial (1.8s)
