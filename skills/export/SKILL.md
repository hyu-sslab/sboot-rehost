---
name: export
description: 완성된 리호스팅을 "빌드 없이 바로 실행" 가능한 공유 키트로 내보낸다. active(또는 workdir=<id>) 워크스페이스의 목표 등급 완료를 확인한 뒤, examples/ 구조처럼 프리빌트 QEMU + 펌웨어/디스크 이미지 + machine 소스 + 스크립트 + docs + evidence 를 rehost_exports/<model>_<build>/<target>/ 에 조립. 이 폴더는 항상 gitignore. 생성 위치를 사용자에게 안내.
disable-model-invocation: true
---

당신은 **결과물 내보내기(export)** 오케스트레이터. 사용자가 sboot/kernel 목표까지 도달한 뒤
`/sboot-rehost:export` 를 부르면, **다른 사람이 빌드 없이 바로 실행**할 수 있는 키트를 만든다.

- 대상: active(또는 `workdir=<id>`) 워크스페이스.
- 산출: `<cwd>/rehost_exports/<model>_<build>/<target>/` (등급별로 폴더가 하나씩).
- **이 폴더들은 항상 gitignore** (프리빌트 QEMU·펌웨어 대용량/저작권).

---

## Step 0 — 완료 확인 (★ 미완이면 export 금지)

INPUT.md 의 `target` 확인 후 그 등급의 **목표 도달**을 검증 (`start` 가 쓴 슬롯이다. 슬롯이나 파일이 없는
옛 워크스페이스는 `PROGRESS.md` 머리말의 `목표 등급` 을 읽고, 그것도 없으면 등급을 추측하지 말고 "목표 등급을 알 수 없다 —
export 불가" 로 끝낸다). 완료 조건은 **셋**이고, 하나라도 빠지면 export 하지 않는다:
1. **게이트 3/3 통과.** `VERIFICATION.md` 가 `VERIFIED`(출처 검증 통과)여야 한다. `UNVERIFIED`
   이면 "출처 검증 실패 — export 불가" 안내 후 종료.
2. **목표 마일스톤 도달.** 등급별 최종 칸: **F1**=마지막 스테이지 진입 (표면이 있으면 표면까지),
   **F2**=`kernel_alive`, **F3**=`rootfs` 마운트. 콘솔·커널 로그·VERIFICATION 으로 확인한다.
   미도달이면 "미완 — export 불가" 안내 후 종료. (`kernel_entry` 는 부트로더가 점프를 선언한
   것이라 F2 의 최종 칸이 아니다.)
3. **검증 우회 건수를 명시.** `VERIFICATION.md` 첫 줄과 `verdict_script.json` 의 `verify_bypass`
   를 읽어 건수를 확인한다. **0 보다 커도 export 는 막지 않는다** — 막는 것이 아니라 키트의
   모든 문서에 건수를 병기해 도달을 정직하게 서술한다 ("F2 (verify_ok 우회 N건)"). 건수가
   `VERIFICATION.md` 에 없으면 완료가 아니다.

완료면: `bash <PLUGIN>/scripts/journal.sh <WS> session-start "/sboot-rehost:export" "키트 생성 <target>"`.

## Step 1 — 대상 경로 결정

- `model`/`build` = INPUT.md 슬롯 (없으면 워크스페이스 이름 `<model>_<build>`). firmware key = `<model>_<build>` (build 미상이면 `<model>_<id>`).
- `DEST = <cwd>/rehost_exports/<firmware>/<target>/`. 이미 있으면 갱신 전 확인(덮어쓰기 경고).

## Step 2 — 키트 조립 (기계적)

프리빌트 QEMU 경로 확인: `~/qemu-build/qemu-10.2.2/build/qemu-system-aarch64`.
`scripts/make_export.sh` 호출 (env 로 파라미터):

```
WS=<workspace> DEST=<dest> \
QEMU=~/qemu-build/qemu-10.2.2/build/qemu-system-aarch64 \
MACHINE=<머신 이름> \
FAMILY=<INPUT.md 의 soc_family> \
[SURFACE=shell|none] [INPUT_CMD=help] \
[RUN_TIMEOUT_S=<회차가 쓴 시간 한도(초)>] \
[EUFS_LU_IMAGE=<합성 매체 lu0.img> EUFS_LBS=4096] \
[BUNDLE_FIRMWARE=0] \
bash <PLUGIN>/scripts/make_export.sh
```

`MACHINE` 은 회차가 `-M` 으로 넘긴 이름이다. 파이프라인이 `<slug>-full` (slug = 기종을 소문자로, 영숫자만 남긴
것. 파이프라인의 `machine` 상수)로 이름 붙이고, INPUT.md 에는 이 슬롯이 없다. 틀리면 QEMU 가 머신을 못
찾으므로 `qemu-system-aarch64 -M help | grep <이름>` 으로 확인한다. `SURFACE` 는 `STATIC.md` 에 static-analyzer 가
도출한 표면이 `none` 일 때 `none` 으로 준다 (INPUT.md 의 `bl_surface` 는 시작 시점의 `unknown` 일 수 있다).

이게: `bin/`(프리빌트 QEMU) + `firmware/`(부트로더 컨테이너 + **합성 매체 lu0.img**) + `machine/`(machine.c
또는 machine_kernel.c + `<hci>.c/.h` + `bypasses.md`) + `scripts/`(patch·build) +
`evidence/` + turnkey `run.sh`·`setup.sh`·`.gitignore` 생성.

- **`run.sh` 는 합성 매체를 넘긴다** (`-drive …,id=lu0,snapshot=on`). 통합 체인은 부트로더가 매체에서
  다음 단계를 읽으므로, 컨테이너만 넘기는 키트는 회차에서 돈 것을 재현하지 못한다.
- **`run.sh` 는 회차가 돈 조건으로 돈다.** 조건이 다르면 같은 펌웨어가 다른 칸에서 멈춘다.
  - 시간 한도는 회차가 쓴 값이다 (`RUN_TIMEOUT_S` 로 주거나, 워크스페이스 `input_summary.json` 의
    `timeout_s`, 둘 다 없으면 `run_full.sh` 의 기본값 200 초). 20 초 같은 짧은 한도는 체인이 커널까지
    가기 전에 끝나 `kernel_alive` 를 키트에서 관측할 수 없다. 받는 사람은 `RUN_TIMEOUT_S=<초> bash run.sh`
    로 덮을 수 있다.
  - `06_machine` 소스에 `handoff_tick` 이 있는 혼합 아키텍처 머신은 `-accel tcg,thread=single` 로
    돈다 (`run_full.sh` 와 같다. 다중 스레드 TCG 에서 핸드오프 감시기가 안전한지 알려지지 않았다).
  - `-cpu` 는 주지 않는다. 회차도 주지 않고 머신의 기본 CPU 를 쓴다. 머신이 허용하지 않는 형을 주면
    QEMU 가 거부하고, 혼합 아키텍처 머신은 두 CPU 를 스스로 만든다. `CPU=<형>` 은 그 형이 필요하다고
    **알 때만** 주고, 혼합 머신에서는 값을 줘도 넘기지 않는다.
- `SURFACE=none` 이면(표면 없는 부트로더) `run.sh` 는 명령을 치지 않는다. `FAMILY=mediatek` 이면
  `scripts/build.sh` 가 `patch_qemu_core.py --family mediatek` 를 적용한다 (그 계열은 `cpu.c`
  패치 하나가 없으면 AArch32 CPU 를 만들 수 없다). 값을 주지 않으면 이전 동작(exynos 세트)이다.
- `memdump_plan.json` 이 있는 워크스페이스는 키트에 메모리 덤프 관측기를 함께 넣고 `run.sh` 가
  회차와 같은 방식으로 돌린다. 이것이 없으면 UART 로 커널 로그가 안 나오는 펌웨어의
  `kernel_alive` 를 키트에서 확인할 수 없다. 회차(`run_full.sh`)처럼 머신이 쓰지 않아야 할 영역을
  `REHOST_MEMDUMP_REGION=<base>:<size>` 로 QEMU 환경에 내보내고(계획에서 읽는다), 작업 폴더에
  `kernel_task_regex.txt` 가 있으면 키트의 `scripts/` 에 넣어 `KERNEL_TASK_REGEX` 로 넘긴다
  (환경에 명시한 값이 우선).
- **펌웨어를 키트에 넣을 수 없으면 (`BUNDLE_FIRMWARE=0`)**: 저작권이나 용량(예: 9 GB 급 합성 매체)
  때문이다. `firmware/` 에는 `README.txt` 와 `SHA256SUMS`(돌렸을 때의 컨테이너·매체 해시)만 있고,
  받는 사람이 자기 펌웨어에서 같은 파일을 만들어 두면 `run.sh` 가 해시를 대조한 뒤에만 돌린다.
  다르면 멈춘다 (`SKIP_SUM_CHECK=1` 로 건너뛸 수 있으나 그 결과는 키트의 기록과 같다고 말하지 않는다).
  `lu_manifest.json` · `lu_provenance.json` 이 키트 루트에 있어 매체를 다시 만드는 근거가 된다.

`evidence/` 에는 **사람이 읽는 기록과 기계가 읽는 측정치가 둘 다** 들어간다:
`VERIFICATION.md` `ANALYSIS.md` `PROGRESS.md` `JOURNAL.md` `STATIC.md` `stage_map.json` `RESUME.md`
`INPUT.md` 콘솔·요약 로그 + 하니스 입력 기록(`input_*.txt`, `input_summary.json`) +
관측 채널의 나머지(`kernel_*.log` 메모리 덤프 병합, `host_*.txt` QEMU 호스트 줄 — **증거 아님**,
`memdump_*.json`, `reset_*.json`, `avb_negative.txt`) +
**`metrics.jsonl`**(시간·토큰) **`rounds.jsonl`**(회차별 지문/분류/fixer/효과)
`blockers.jsonl` `verdict_script.json`(스크립트 1 차: 게이트 3항 + 참고 지표 + 검증 우회 보고) `analysis.json`.

**`ANALYSIS.md` 는 `make_export.sh` 가 `analyze_run.py` 를 돌려 만든다.** 시간·토큰 총량만
넘기면 받는 사람이 jsonl 을 직접 읽어야 하므로, 기록에서 계산되는 것은 계산해서 넣는다:

| 절 | 답하는 질문 |
|---|---|
| 2 | 단계별로 시간과 토큰이 얼마나 들었나 |
| 3 | 어느 회차가 오래 걸렸나 (재분석·재생성 시간은 분리) |
| 4 | 어느 정지점에 회차를 가장 많이 썼나 |
| 5 | 관측이 안 바뀐 정체 구간은 어디였고 무엇이 그것을 끝냈나 |
| 6 | 분류·담당별 분포와 관측을 바꾼 비율 |
| 7 | 실제로 부팅을 전진시킨 변경은 무엇이었나 |
| 10 | 왜 오래 걸렸나 — 관측·비용·근거 3 항으로 |
| 11 | 기록 자체의 한계 (번호 중복, 누락된 측정) |

**대용량 이미지(super/disk)**: make_export 가 자동으로 못 넣은 것은 직접 `firmware/` 로
복사. 너무 크거나 넣을 수 없으면 `BUNDLE_FIRMWARE=0` 으로 다시 조립한다 (위). 합성 매체가
워크스페이스 밖에 있으면 `EUFS_LU_IMAGE` 로 경로를 준다.

## Step 3 — 문서 생성 (docs/ + README + HOW-TO-RUN)

워크스페이스의 JOURNAL/PROGRESS/bypasses/VERIFICATION + `rounds.jsonl`/`metrics.jsonl` 을
근거로 `DEST/docs/` 에 서술:
- `01_what-was-built.md` — 무엇을 리호스트했나 (등급·도달 지점).
- `02_boot-chain.md` — 부팅 체인에서 어느 스테이지를 실행했고 어디를 건너뛰었나.
- `03_trial-and-error.md` — JOURNAL 의 시행착오(원인/분석/해결) + `rounds.jsonl` 의
  분류 분포·시도한 변경 목록 요약.
- `04_timeline.md` — JOURNAL 세션 시각 + **`ANALYSIS.md` 2·3 절**(단계별 소요·비용,
  소요가 길었던 회차). 수치를 다시 추정하지 말고 `ANALYSIS.md` 의 값을 인용한다.
- `07_cost-analysis.md` — **`ANALYSIS.md` 4·5·7·10 절**을 근거로: 어느 정지점이 회차를
  가장 많이 먹었는지, 정체 구간이 무엇으로 끝났는지, 어느 변경이 실제로 부팅을
  전진시켰는지, 왜 오래 걸렸는지. 논문·보고서에 그대로 옮길 수 있는 수준으로 쓴다.
- `05_bypasses.md` — `06_machine/bypasses.md` (`[대상/이유/방법/부작용]`).
- `06_verification.md` — 게이트 3항 **2 단 검증** 결과: 스크립트 1 차(`verdict_script.json`) 와
  verifier 2 차(`VERIFICATION.md`) 를 **둘 다** 싣고, 판정이 달랐다면 어느 쪽이 이겼고
  근거가 무엇인지 명시 (올리는 방향 override 는 byte 증거가 있어야 유효).
  **검증 우회 보고(`verify_bypass`)의 건수와 신호를 함께 싣는다.** 건수가 0 보다 크면 모든
  문서(README · 01 · 06)에서 도달을 "F2 (verify_ok 우회 N건)" 로 쓰고 "F2 도달"로 줄이지 않는다.
  음성 시험을 돌린 적이 없으면 "입증하지 못함" 으로 쓴다.

`DEST/README.md`(개요 + 한 줄 실행 + **실행 비용과 소요** 요약) + `DEST/HOW-TO-RUN.md`
(전제·실행·재빌드). 모든 서술은 실제 기록 근거로만 (지어내기 금지, 정직성).

### 문서 서술 규칙 (docs/ · README · HOW-TO-RUN 전부)

- 자연스럽고 공식적인 한국어로 쓴다. 구어체·감탄·과장은 쓰지 않는다.
- **용어를 새로 만들지 않는다.** 현업 통용 용어이거나 이 저장소가 이미 쓰는 용어
  (정지점 · 회차 · 우회 · 마일스톤 · 부팅 깊이 · 도출)만 쓴다. `fastboot` · `UART` ·
  `MemoryRegion` 처럼 그대로 쓰는 것이 표준인 말은 억지로 옮기지 않는다.
- **항목화한다.** 줄글 문단을 늘어놓지 않는다. 비교할 값이 둘 이상이면 표, 순서가 있으면
  번호 목록, 그 밖에는 굵은 표제어를 단 글머리표를 쓴다.
- 수치에는 근거 파일을 붙인다 — "오래 걸렸다" 가 아니라 "1 시간 40 분 (`ANALYSIS.md` 5 절)".
- 확인하지 못한 것은 확인하지 못했다고 적는다. 빈칸을 추측으로 채우지 않는다.

## Step 4 — gitignore 보장 (★ 항상)

`<cwd>/rehost_exports/.gitignore` 에 `*` 를 써서 **exports 전체를 git 미추적**으로:
```
bash -c 'mkdir -p "<cwd>/rehost_exports"; printf "*\n" > "<cwd>/rehost_exports/.gitignore"'
```
(키트 내부에도 make_export 가 `.gitignore`(bin/ firmware/ *.img) 를 둠.)

## Step 5 — 통지 (★ 생성 위치 안내)

```
== export 완료 ==
생성 위치:  <cwd>/rehost_exports/<firmware>/<target>/     (git 미추적)
포함:  bin/qemu-system-aarch64 (프리빌트) · firmware/ · machine/ · scripts/ · docs/ · evidence/ · run.sh
바로 실행(받는 사람):  cd <경로> && bash run.sh     (오류 시 bash setup.sh 먼저)
공유:  이 폴더를 zip/복사로 전달 (git 에는 안 올라감).
같은 펌웨어를 다른 등급으로:  그 워크스페이스를 active 로 두고 /sboot-rehost:export.
```

`journal.sh <WS> session-end "/sboot-rehost:export" "키트 -> rehost_exports/<firmware>/<target>"`.

---

## 정직성

- **미완이면 export 금지** (게이트 3/3 미통과, 목표 마일스톤 미도달, 또는 검증 우회 건수가
  기록에 없음). 완료로 위장 금지.
- **검증 우회가 있는 실행을 우회 없는 실행처럼 서술하지 않는다.** 건수는 모든 문서에 병기한다.
- docs/evidence 는 실제 JOURNAL/VERIFICATION/콘솔 근거로만. 없는 결과 지어내지 말 것.
- export 폴더는 항상 gitignore (펌웨어 저작권·대용량). 생성 위치를 반드시 사용자에게 안내.
