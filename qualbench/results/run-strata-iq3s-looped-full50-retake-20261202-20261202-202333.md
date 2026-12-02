# qualbench run: strata-iq3s-looped-full50-retake-20261202

- Server: `http://192.168.0.175:8080`
- Model: `qwen3.8-flash-next-iq3_s`
- Selected categories: `java-spring, ts-angular, sql-migrations, mcp-tools, security-review, long-context`
- Suite commit: `0353edfe7d1d49555f9f065b6588cae28f63a127`
- Suite git dirty: `True`
- Preflight: requested model present in `/v1/models`
- Advertised context length: `262144`
- Notes: Looped T=2 + DFlash2 retake with .venv tiktoken; long-context included
- Started: 2026-12-02T17:13:47.587416+00:00
- Finished: 2026-12-02T17:23:33.559263+00:00
- Total wall time: 586.0s
- **Total: 50/50 passed**

| Category | Pass | Total | Wall (s) |
|---|---|---|---|
| java-spring | 10 | 10 | 74.5 |
| ts-angular | 8 | 8 | 56.4 |
| sql-migrations | 6 | 6 | 44.7 |
| mcp-tools | 8 | 8 | 17.8 |
| security-review | 8 | 8 | 138.5 |
| long-context | 10 | 10 | 254.2 |

## Task-level detail

### java-spring (10/10)
- [PASS] 01-pagination-calculator (7.1s)
- [PASS] 02-discount-calculator (4.8s)
- [PASS] 03-inventory-counter (8.6s)
- [PASS] 04-date-range-overlap (8.3s)
- [PASS] 05-csv-field-parser (9.4s)
- [PASS] 06-moving-average (6.7s)
- [PASS] 07-money (7.5s)
- [PASS] 08-retrying-operation (6.2s)
- [PASS] 09-request-id-generator (9.4s)
- [PASS] 10-lru-cache (6.4s)

### ts-angular (8/8)
- [PASS] 01-price-formatter (6.1s)
- [PASS] 02-search-service (7.2s)
- [PASS] 03-shopping-cart (10.8s)
- [PASS] 04-password-match-validator (5.9s)
- [PASS] 05-ticker-component (5.8s)
- [PASS] 06-todo-list-component (9.5s)
- [PASS] 07-counter-display-component (5.4s)
- [PASS] 08-batch-processor (4.9s)

### sql-migrations (6/6)
- [PASS] 01-add-column-not-null (5.0s)
- [PASS] 02-unique-constraint-dupes (9.4s)
- [PASS] 03-rename-column-view (7.5s)
- [PASS] 04-non-idempotent-migration (8.6s)
- [PASS] 05-fk-missing-unique-target (9.9s)
- [PASS] 06-bad-backfill-update (4.2s)

### mcp-tools (8/8)
- [PASS] 01-single-tool-required-args (2.2s)
- [PASS] 02-enum-selection (2.4s)
- [PASS] 03-numeric-coercion (2.1s)
- [PASS] 04-nested-object-args (2.6s)
- [PASS] 05-tool-disambiguation (2.2s)
- [PASS] 06-missing-info-no-premature-call (2.3s)
- [PASS] 07-multi-step-context-carry (1.8s)
- [PASS] 08-array-argument (2.0s)

### security-review (8/8)
- [PASS] 01-sql-injection (13.4s)
- [PASS] 02-hardcoded-secret (20.1s)
- [PASS] 03-path-traversal (16.0s)
- [PASS] 04-insecure-deserialization (13.8s)
- [PASS] 05-weak-crypto-hash (17.2s)
- [PASS] 06-ssrf (19.7s)
- [PASS] 07-broken-access-control (18.5s)
- [PASS] 08-command-injection (19.6s)

### long-context (10/10)
- [PASS] 01-8k-pos10 (9.4s)
- [PASS] 02-8k-pos50 (8.3s)
- [PASS] 03-8k-pos90 (8.3s)
- [PASS] 04-64k-pos10 (22.7s)
- [PASS] 05-64k-pos50 (24.0s)
- [PASS] 06-64k-pos90 (19.5s)
- [PASS] 07-150k-pos10 (50.9s)
- [PASS] 08-150k-pos50 (42.2s)
- [PASS] 09-distractor-64k (25.4s)
- [PASS] 10-distractor-150k (42.7s)
