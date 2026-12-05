# Compare: Qwen4-35B-A3B vs Flash-Next IQ3_S

Дата окна: **2026-12-04…05**. Хост `.175`, GPU0 4090.

| | Qwen4 IQ4 @262k MTP off | Qwen4 IQ4 @262k **MTP on** | Qwen4 **Q4_K_XL** @262k **MTP on** | Flash-Next IQ3_S stock |
|---|---|---|---|---|
| Endpoint | `:18080` | `:18080` | `:18080` | `:8080` |
| Context | **262144** | **262144** | **262144** | 262144 |
| MTP | off | **on** (`--mtp …/mtp-rt --spec 4`) | **on** (тот же sidecar) | on |
| Qualbench | 46/50 | 47/50 | **48/50** | 39/40 (long-ctx выкл.) |
| Wall qualbench | 396s | 359s | **371s** | 272s |
| Smoke tok/s | — | ~263 | **~251** (67 tok / 0.27s) | — |
| VRAM GPU0 | ~21 GiB | ~23 GiB | **~23 GiB** | — |
| Agentbench default | 49p/6f | 49p/6f | **49p/6f** | — |
| Отчёт | `…262k-coding-…` | `…262k-mtp-202612042349-…` | `…q4kxl-262k-mtp-202612051054-…` | `…stock-full50-20261202-…` |

## Qualbench @262k — по категориям

| Category | IQ4 MTP off | IQ4 MTP on | **Q4_K_XL MTP on** |
|---|---|---|---|
| java-spring | 10/10 | 10/10 | **10/10** |
| ts-angular | 8/8 | 7/8 | **8/8** |
| sql-migrations | 4/6 | 4/6 | **4/6** |
| mcp-tools | 8/8 | 8/8 | **8/8** |
| security-review | 6/8 | 8/8 | **8/8** |
| long-context | 10/10 | 10/10 | **10/10** |
| **Total** | **46/50** | **47/50** | **48/50** |

### Вывод Q4_K_XL vs IQ4

- Качество: **+1** к лучшему IQ4 (48/50); ts-angular снова **8/8** (у IQ4 MTP on был флап 7/8).
- SQL fails те же два (`02-unique-constraint-dupes`, rename/view schema) — не регрессия quant.
- Скорость: wall suite ~как IQ4 MTP; smoke decode **~251 tok/s** (чуть ниже IQ4 ~263).
- VRAM: ~23 GiB — комфортно на 24 GiB при ctx 262k + MTP + expert cache.
- Agentbench: идентичный профиль **49p/6f** (count_tokens 401, tool `/etc`, think-off XPASS, tool_choice=required).

### Apples-to-apples без long-ctx (40 задач)

- Q4_K_XL MTP on: **38/40**
- IQ4 MTP on: **37/40**
- IQ4 MTP off: **36/40**
- Flash-Next: **39/40**

## UD-Q4_K_XL — инцидент и фикс (2026-12-05)

| Попытка | Qualbench | Причина |
|---|---|---|
| 1 (битый shard1) | **0/50** HTTP 503 | NaN `#879`; local SHA `27e907cd…` ≠ HF `c70ce391…` (size совпал) |
| 2 (redownload) | **48/50** | 8-part CDN → SHA OK → prepare → serve MTP |

Shard2 был OK (`419b9385…`). Битый файл: `…00001….gguf.bad-sha-*`.

## Q8 / дальше

- Full Unsloth Q8 (~60 GiB): не first-class в Strata; ≥128k только с heavy CPU-MoE.
- First-class «Q8»: Strata **Balanced + PLE Q8** @262k.
- Для coding на 4090: **Q4_K_XL + MTP** сейчас лучший measured quality в окне; IQ4 — чуть быстрее / тот же agentbench.

## Ops

- Окно живо: `strata-qwen4-ud-q4_k_xl-18080`, `model_name=qwen4-35b-a3b-ud-q4_k_xl`.
- Sidecar MTP: `/mnt/data/qwen4/gguf/staging-ud-iq4_xs/mtp-rt`.
- Retest: `AGENTBENCH_URL=http://127.0.0.1:18080 strata-results/20261204-qwen4-window/run-q4-mtp.sh` (с WS нужен SSH tunnel `:18080`).
- Restore Flash-Next: `systemctl --user stop strata-qwen4-ud-q4_k_xl-18080 && systemctl --user start strata-iq3_s`
