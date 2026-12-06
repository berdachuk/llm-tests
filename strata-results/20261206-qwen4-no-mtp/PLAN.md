# План: полный suite UD-Q4_K_XL **без MTP** (прод `:8080`)

Дата плана: **2026-12-06**. Хост `.175`, GPU0 4090.  
Цель: apples-to-apples с окном `20261205-qwen4-full-suite` (тогда MTP on),  
чтобы измерить quality/speed регрессию после отключения MTP в проде.

## Предусловия (уже сделано 2026-12-06)

| Check | Expected |
|---|---|
| Unit | `strata-qwen4-ud-q4_k_xl-8080` active + enabled |
| Config | `/mnt/data/qwen4/strata-qwen4-35b-a3b-ud-q4_k_xl-8080.json` |
| MTP | **off**: нет `--mtp`, `drafting=off`, `mtp=false`, `--spec 2` |
| Vision | **on** (`--vision` + mmproj-BF16) |
| Ctx | `262144` |
| Served id | `qwen4-35b-a3b-ud-q4_k_xl` (Bifrost `llm-88/…`) |
| Smoke (до suite) | `def fib` ok; coding probe ~**141** tok/s (было ~251 с MTP) |
| Backup MTP-on | `…-8080.json.bak-mtp-on-20261206-143433` |

🚫 Не трогать GPU1 (ASR/TEI). 🚫 Не возвращать Flash-Next без явного запроса.  
Ключ: `QUALBENCH_API_KEY_FILE` → `avroflex-infra/k8s/secrets/strata-api-key.txt` (не печатать).

## Endpoint для harness

Прод слушает **`:8080`** (не `:18080`). С WS нужен туннель:

```bash
ssh -f -N -L 127.0.0.1:8080:127.0.0.1:8080 berda@192.168.0.175
export AGENTBENCH_URL=http://127.0.0.1:8080
export AGENTBENCH_MODEL=qwen4-35b-a3b-ud-q4_k_xl
```

Либо скопировать `../20261205-qwen4-full-suite/run-full-suite.sh` →
`run-full-suite.sh` в этой папке и сменить дефолтный URL/порт на `8080`,
tag prefix на `qwen4-q4kxl-nomtp-`.

## Порядок suite (как Looped / Q4+MTP full)

| # | Suite | Команда / артефакт | Baseline MTP-on |
|---|---|---|---|
| 0 | smoke coding | `fib` probe → `smoke.log` + tok/s | ~251 tok/s |
| 1 | qualbench-50 | `run_all.py --tag qwen4-q4kxl-nomtp-…-qual` | **48/50**, wall 371s |
| 2 | agentbench default | `pytest -m 'not slow and not concurrency and not large_context'` | 49p/6f |
| 3 | agentbench full | `--run-slow --run-concurrency` | 57p/6f |
| 4 | HumanEval 164 | `publicbench/humaneval_openai.py` → отдельный out-dir `…-nomtp-humaneval` | **0.951** |
| 5 | LiveCodeBench v5 | `lcb_runner` + `LCB_SAVE_NAME=Qwen4-Q4KXL-NoMTP` (не перетирать MTP json) | **0.595** |
| 6 | MM smoke | `qualbench` multimodal smoke (16) | **16/16**, ~192 tok/s |
| 7 | MMMU-subset | 60 items | **50/60 = 83.3%** |
| 8 | Video-MME | 15 clips / 8 frames | **10/15 = 66.7%** |

Ожидаемый wall всего suite: **~45–70 мин** (без MTP decode медленнее; MM/LCB доминируют).

## Критерии сравнения

Зафиксировать в `RESULTS.md` / `COMPARE.md`:

1. Qualbench total + по категориям vs MTP-on 48/50.  
2. HE / LCB pass@1 (тот же protocol: HE default; LCB n=1 T=0.2).  
3. Agentbench fail shape (ожидаем тот же 6 known fails).  
4. MM smoke / MMMU / Video — pass rate и avg tok/s.  
5. Coding smoke tok/s и VRAM (`nvidia-smi` GPU0) — ожидаем **ниже VRAM** и **ниже tok/s** vs MTP.  
6. Engine cmdline: подтвердить отсутствие `--mtp` в начале и конце прогона.

## DoD

- [ ] `run-full-suite.sh` (или пошаговый прогон) завершён, `suite.log` полный  
- [ ] `RESULTS.md` со сводной таблицей  
- [ ] `COMPARE.md`: No-MTP vs MTP-on (этот стек) + кратко vs Flash stock  
- [ ] LCB json сохранены в `…/LiveCodeBench/output/Qwen4-Q4KXL-NoMTP/`  
- [ ] Прод `:8080` после suite всё ещё **MTP off** (не откатили конфиг)  
- [ ] Короткий апдейт в `avroflex-infra/docs/qwen4-35b-a3b-175-deployment-plan.md` со ссылкой на результаты

## Rollback MTP (только по явному запросу)

```bash
# на .175: вернуть bak и restart unit
cp -a /mnt/data/qwen4/strata-qwen4-35b-a3b-ud-q4_k_xl-8080.json.bak-mtp-on-20261206-143433 \
      /mnt/data/qwen4/strata-qwen4-35b-a3b-ud-q4_k_xl-8080.json
systemctl --user restart strata-qwen4-ud-q4_k_xl-8080.service
```

IaC helper (MTP off снова): `avroflex-infra/llm-88/strata/disable-mtp-q4-8080.sh`.
