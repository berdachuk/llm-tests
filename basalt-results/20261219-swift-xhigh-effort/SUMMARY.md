# SUMMARY — Swift effort check on `.73`

Дата: **2026-12-19 … 2026-12-20** · `http://127.0.0.1:18098` · `qwen4-35b-a3b-swift-nvfp4`  
Engine: Basalt **0.9.0** · ctx **524288** · one slot  
`.175` и OpenCode не трогали. Serve config не меняли.

План: [`PLAN.md`](PLAN.md).  
Старый 512k suite на коротком cap: [`../20261219-swift-512k-full/SUMMARY.md`](../20261219-swift-512k-full/SUMMARY.md).

Вопрос: на этом NVFP4 стенде xhigh лучше low и high, если лимит ответа сильно выше 4096.

## Протокол

Один прогон на режим. Сэмплинг как у опубликованных 512k прогонов:

- HumanEval: `temperature=0`, все 164
- LiveCodeBench `release_v5`: `temperature=0.2`, `n=1`, `--evaluate`

Изменено специально:

- лимит ответа **32768** на обеих сюитах
- effort **low**, **high**, **xhigh**
- LCB `--openai_timeout 600`

Это не вендорский протокол. На карточке: BF16, vLLM, `temperature=1.0`, три парных прогона. Локальные цифры ниже сравниваются между собой. Их нельзя ставить рядом с вендорскими 72.16% как один и тот же замер.

Smoke xhigh прошёл: content `OK`, reasoning 68 chars, finish `stop`, 18 reasoning tokens.

Между LCB low и LCB high пайплайн остановился на `cp` в тот же путь: `output/` у раннера уже symlink в data dir. High и xhigh догнаны через `resume-lcb.sh`. На сами оценки это не влияет.

## Итог

| Suite | low | high | xhigh |
|---|---|---|---|
| HumanEval pass@1 | **0.963** (158/164) | **0.976** (160/164) | **0.970** (159/164) |
| HumanEval wall | 232.2 s | 294.4 s | 356.2 s |
| HumanEval generation | 189.9 s | 252.1 s | 314.7 s |
| LCB v5 pass@1 | **0.659** (580/880) | **0.736** (648/880) | **0.741** (652/880) |
| LCB generation | 3:40:06 | 4:43:00 | 4:27:36 |
| LCB eval | 03:31 | 02:26 | 02:25 |

HumanEval лучший на **high**. LCB лучший на **xhigh**, на 4 задачи выше high. Это один прогон LCB при `temperature=0.2`. High выиграл 74 задачи, которые xhigh проиграл. xhigh выиграл 78 задач, которые high проиграл.

Старый опубликованный 512k прогон остаётся отдельно: HumanEval **0.927** при low и `max_tokens=2048`, LCB **0.617** при low и `max_tokens=4096`. На том же low, но с cap 32768, HumanEval стал **0.963**, LCB **0.659**. Easy на LCB low/32768 при этом **252/279**, ниже прежних **261/279**. Рост общего LCB нельзя списывать только на лимит: сэмплинг 0.2, и в старом прогоне было 18 пустых кодов, в новом low пустых кодов 0.

## HumanEval

Пустых completion нет. Самый длинный видимый код: low 2232, high 2128, xhigh 2042 символа.

Fail:

- low: HumanEval/93, 107, 118, 120, 127, 145
- high: HumanEval/32, 91, 113, 145
- xhigh: HumanEval/91, 108, 130, 145, 163

HumanEval/145 не взял ни один режим. HumanEval/32 не взял high. В старом low/2048 прогоне HumanEval/32 тоже падал.

Артефакты:

- `/mnt/nvme1n1p1/llm-tests-data/publicbench/basalt-swift-nvfp4-512k-humaneval-low-32k/`
- `/mnt/nvme1n1p1/llm-tests-data/publicbench/basalt-swift-nvfp4-512k-humaneval-high-32k/`
- `/mnt/nvme1n1p1/llm-tests-data/publicbench/basalt-swift-nvfp4-512k-humaneval-xhigh-32k/`

## LiveCodeBench release_v5

| | easy | medium | hard |
|---|---|---|---|
| low, cap 32768 | 252/279 · **90.3%** | 225/331 · **68.0%** | 103/270 · **38.1%** |
| high, cap 32768 | 268/279 · **96.1%** | 252/331 · **76.1%** | 128/270 · **47.4%** |
| xhigh, cap 32768 | 262/279 · **93.9%** | 255/331 · **77.0%** | 135/270 · **50.0%** |
| low, cap 4096, старый прогон | 261/279 · 93.5% | 206/331 · 62.2% | 76/270 · 28.1% |

Пустой извлечённый код: low 0, high 0, xhigh 1 (`abc386_f`, hard, fail). Пустых `output_list` нет.

xhigh относительно low добрал 128 задач и потерял 56. High добрал 129 и потерял 61.

Save names: `Basalt-Swift-Qwen4-NVFP4-512k-{low,high,xhigh}-32k` в `/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/`.

## Что это значит для режима

Карточка и ролик просят Swift только на xhigh. На этом NVFP4 стенде полный прогон с cap 32768 это не подтвердил как ясный выигрыш.

- HumanEval, `temperature=0`: high 160/164, xhigh 159/164, low 158/164.
- LCB, один прогон, `temperature=0.2`: xhigh 652/880, high 648/880, low 580/880.
- Серверный дефолт без `reasoning_effort` остаётся **high**.
- OpenCode по-прежнему без варианта xhigh. Профиль не переключали.
- Для сверки со старой таблицей 512k оставлять low и короткий cap того прогона.
- Если поднимать effort, лимит ответа держать большим. OpenCode уже стоит на 65536.

Qualbench, agentbench и multimodal в этот прогон не входили.
