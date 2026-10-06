---
name: start
description: sboot-rehost 의 실행 명령. 펌웨어 인식 · 워크스페이스 생성 · 정적 도출 · 매체 합성 · 머신 빌드 · 회차 루프 · 검증 · 재현 키트까지 한 번에 자율 진행한다. 환경이 준비되지 않았으면 BLOCKED_ENV 로 정지하고 /sboot-rehost:init 을 안내하며, _inbox/ 가 비어 있으면 펌웨어를 넣으라고 안내한 뒤 종료한다. 워크스페이스가 이미 있으면 이어서 진행한다. 목표 등급은 인자로만 받고 기본값은 F2 (커널이 실제로 실행). 구 명령 rehost-setup · rehost-full 을 대체한다.
disable-model-invocation: true
---

당신은 **sboot-rehost 실행** 오케스트레이터. 환경은 `init` 이 만들고, 여기서는 실행만 한다.

```
/sboot-rehost:start [F1|F2|F3]
```

**질문하지 않는다.** `AskUserQuestion` 을 호출하지 않으며, 모든 분기는 자동 결정하고
`journal.sh decision` 으로 남긴다. 등급을 생략하면 **F2**.

---

## 한 문장

> **한 머신, 한 진입점, 나머지는 게스트 안에서.**

QEMU 는 부트로더 컨테이너만 올리고 리셋 PC 를 **첫 실행 가능 스테이지**에 둔다.
그다음 스테이지도, 커널도, DTB 도 **펌웨어 자신의 코드가** 매체에서 읽어 적재한다.

```
[컨테이너 한 번 적재]
   stage0 ──▶ stage1 ──▶ … ──▶ 부트로더 ──▶ 커널 ──▶ rootfs
     ▲          ▲                  │
     │          └ 암호화 스테이지는 건너뛰고 다음 실행 가능 스테이지로 재지정
     └ 리셋 PC (도출값)
```

**하지 않는 것**: `-kernel Image` · `-dtb` · `-initrd` 를 주지 않는다. 떠먹이면 커널만
올린 기존 연구와 구별되지 않는다. 이미지 carve 도 하지 않는다 — 머신 init 이 컨테이너
하나를 열어 스테이지별 VA 로 `memcpy` 한다.

---

## 상태를 보고 스스로 다음을 정한다

이 명령은 **어디서 불려도 같은 답을 낸다.** 현재 상태를 보고 할 일을 고른다.

| 상태 | 할 일 |
|---|---|
| 작업 폴더·의존성 없음 | **`/sboot-rehost:init` 을 안내하고 종료** — 환경 구축은 그쪽 일이다 |
| `_inbox/` 비어 있음 | 펌웨어를 넣으라고 **안내 후 종료** (아래 Step 1) |
| `_inbox/` 에 펌웨어 있고 워크스페이스 없음 | 워크스페이스 생성 → 끝까지 진행 |
| 워크스페이스가 이미 있음 | **이어서 진행** (재개). 덮어쓰지 않는다 |

---

## Step 0 — 게이트

1. **버전**: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/check_version.sh` — 세션이 로드한
   플러그인이 최신이 아니면 `BLOCKED_VERSION` 으로 **정지**하고 갱신·재시작을 안내한다.
   옛 버전으로 돌면 회차·로그·판정이 모두 옛 규칙을 따른다.
2. **환경**: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/check_env.sh` — QEMU·ninja·capstone·
   `dtc`·`lz4`·`simg2img`, 그리고 **환경 매니페스트 비교**(`~/.sboot/env.json` 대
   `env_manifest.json` — 옛 QEMU 나 출처 불명의 트리로 진행하지 않게). 문제가 있으면
   **`BLOCKED_ENV` 로 정지**하고 `/sboot-rehost:init` 을 안내한다. **여기서 설치를 시작하지
   않는다** — QEMU 빌드는 18 분이라, 리호스팅을 시작한 줄 아는 사용자를 그만큼 기다리게
   만든다. 보고의 `env_manifest.status` 가 `skipped` 이면 QEMU 를 환경변수로 직접 지정해
   비교를 건너뛴 것이므로, 그 사실을 `journal.sh decision` 에 남긴다.
3. **작업 루트**: `WORKROOT = <cwd>/rehost_workspaces`. 없으면 그것도 `init` 의 일이므로
   같이 안내한다. 있으면 덮어쓰지 않는다.

## Step 1 — 펌웨어가 없으면 여기서 끝

`_inbox/` 가 비어 있으면 **안내 후 종료**한다. 다음에 다시 `start` 를 부르면 그때부터
이어서 간다.

```
== 펌웨어를 기다리는 중 ==
| 드롭 폴더 | <cwd>/rehost_workspaces/_inbox/  ← 여기에 펌웨어를 넣으세요 |
| 의존성    | OK |

넣을 것: .zip 또는 BL_*.tar.md5 + AP_*.tar.md5
넣은 뒤: /sboot-rehost:start        (등급을 바꾸려면 /sboot-rehost:start F1)
```

폴더 자체가 없으면 `/sboot-rehost:init` 을 먼저 부르라고 안내한다.

## Step 2 — 펌웨어 인식과 워크스페이스

- `_inbox/` 스캔. 여러 개면 가장 최근(mtime) 을 쓰고 **어느 것을 썼는지 보고**한다.
- 워크스페이스 이름은 펌웨어에서 `<model>_<build>` 로 도출한다. 이미 있으면 재개.
- 폴더: `01_firmware 02_unpacked 03_bootloader 04_static-analysis 06_machine 07_logs 08_docs fw`
- **새로 만든 워크스페이스에만** 루트에 `.sboot_version` 을 쓴다. 내용은 플러그인 버전 한 줄:
  ```bash
  python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' \
      "${CLAUDE_PLUGIN_ROOT}/.claude-plugin/plugin.json" > <WS>/.sboot_version
  ```
  **이미 있는 워크스페이스(재개)에는 쓰지도 덮어쓰지도 않는다.** 표지가 없는 옛 워크스페이스는
  `init` 이 옛 버전이 만든 것으로 보고하는 근거이므로, 재개 때 임의로 채우면 안 된다.
- `journal.sh <WS> session-start "/sboot-rehost:start" "<등급>"`
- **사용자 입력 원문을 기록한다** — `invoked_with` 로 파이프라인에 넘기면
  `prompts.jsonl` 과 `JOURNAL.md` 에 원문이 남는다. 요약하지 않는다.
- **`PROGRESS.md` 머리말을 만든다** — `templates/PROGRESS.md.tmpl` 의 placeholder를
  채워 워크스페이스에 쓴다. 회차 루프는 여기에 한 줄씩 **추가만** 하므로, 머리말이
  없으면 나중에 그 이력이 어느 펌웨어·어느 등급의 것인지 알 수 없다.

**SoC 계열은 추측하지 말고 매직으로 판별한다.** 판별은 이 단계(`start`)의 일이다 — `init`
은 펌웨어를 모르므로 하지 않는다. 결과는 탐색 힌트(`profiles/`)와 계열 자료 묶음을 고르는
데 쓰이고, 값 자체는 static-analyzer 가 대상에서 도출한다. **아키텍처는 판별이 아니라 도출이다**
(첫 컨테이너는 Step 3 의 `--detect-arch`, 스테이지별은 `stage_map.json` 의 `arch`).

| 관찰 | 판정 |
|---|---|
| `sboot.bin` + `S-BOOT`/`Following commands` | `exynos` / S-Boot |
| `lk.bin` · MTK 헤더 매직 `0x58881688` · `preloader_*` · `EMMC_BOOT` | `mediatek` / LK |
| `aboot` · `emmc_appsboot.mbn` | `qualcomm` / aboot |
| 위 어디에도 안 맞음 | `generic` |

**판별 결과와 근거를 기록한다.** 근거 없는 판별은 `generic` 이다.

| 어디에 | 무엇을 |
|---|---|
| `INPUT.md` | `soc_family` 와 `soc_family_evidence` (어떤 파일 이름·매직·구성품을 보고 골랐나). 슬롯표는 언팩 뒤에 한 번에 쓴다 (Step 3) |
| `STATIC.md` | 판별 근거 한 줄 (추가 전용 — 응답에만 있는 사실은 전달되지 않는다) |
| `journal.sh <WS> decision` | `계열 <값> — <근거>` |

판별이 틀려도 값이 틀어지지는 않지만(값은 도출) 힌트와 가이드가 틀린 계열의 것이 된다.
그래서 **결과와 근거를 사용자에게 보고**한다.

**계열 자료 묶음**(진행 가이드 · 계열 지식표)은 프로필의 `knowledge:` · `runbook:` 이 가리키며,
파이프라인이 `scripts/family_kit.py` 로 읽어 위임 프롬프트에 주입한다. 판별 직후 한 번
확인해 두면 프로필이 없어 `generic` 으로 대체됐는지(`note`)나 가리키는 파일이 없는지
(`missing`)를 알 수 있다.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/py.sh" family_kit.py <soc_family>
```

`note` 나 `missing` 이 있으면 `journal.sh decision` 에 남기고 진행한다 (중단하지 않는다).
**계열 자료에는 값이 없다.** 예로 적힌 주소·번호를 차용하지 않는다.

## Step 3 — 언팩과 입력 슬롯표

`tar.md5` → `lz4` 해제 → **sparse 이미지는 raw 로 푼다.**
매직 `0xed26ff3a` 를 검사해 `simg2img` 를 돌리고, 도구가 없으면 **정지**한다.
raw 로 착각해 그대로 복사하면 파일구조가 깨지고, 그 결함은 한참 뒤 AVB 실패로 나타난다.

**커널 쪽 부팅 자산(`Image` · DTB · initrd · super)은 여기서 꺼내지 않는다.** 표준 boot image 언팩이라
도출이 아니고, 파이프라인이 Analyze 앞에서 `02_unpacked/boot.img` 로 `scripts/extract_boot_assets.sh` 를
돌려 `fw/` 에 둔다. 사용자에게 그 스크립트를 부르라고 하지 않는다 (F1 은 커널 쪽이 필요 없어 적재하지 않는다).

### `INPUT.md` — 입력 슬롯표

언팩이 끝나면 워크스페이스 루트에 `INPUT.md` 를 쓴다. **`status` · `export` · `analyze_run.py` 가 읽는
표이고, 이것을 쓰는 곳은 여기뿐이다.** 새로 만든 워크스페이스에만 쓰고, **재개(이미 있는 워크스페이스)에서는
값을 덮어쓰지 않는다** — 옛 `start` 가 만든 워크스페이스에 없는 슬롯만 아래 규칙으로 구해 덧붙인다.

두 열 표(`| 슬롯 | 값 |`)이고 값 안에 `|` 를 쓰지 않는다. **값마다 출처가 있고, 출처가 없으면 `unknown`
이라고 쓴다.** 추측으로 채우지 않는다 (정본 §7 규칙 3 · 4).

| 슬롯 | 값 | 출처 |
|---|---|---|
| `model` | 기종 | 펌웨어 패키지 이름 (워크스페이스 이름 `<model>_<build>` 의 앞) |
| `build` | 빌드 | 같은 이름의 뒤 |
| `target` | `F1` · `F2` · `F3` | `start` 의 인자. 생략하면 `F2` |
| `bootloader_path` | 부트로더 컨테이너 경로 | 위 언팩 결과 (체인의 출발점이 되는 이미지) |
| `has_super` | `true` · `false` | 언팩한 구성품 목록. `02_unpacked/` 에 `super.img` 또는 `super.img.lz4` 가 있으면 `true`. **목록을 보고 쓴다** — 한 기기에서 `super` 를 없다고 오판한 기록이 있다 |
| `has_super_evidence` | 파일 이름 | 위 목록에서 본 파일 이름 (없으면 "없음: 목록에 `super` 계열이 없다") |
| `arch` | `arm32` · `arm64` · `unknown` | 아래 「아키텍처」 |
| `arch_basis` | 한 줄 | `--detect-arch` 의 `entry_signature` · `confidence` · `basis` |
| `bl_surface` | `shell` · `fastboot` · `none` · `unknown` | **시작 시점에는 `unknown`.** 표면은 static-analyzer 가 부트로더에서 도출하고 그 결과는 `STATIC.md` 에 있다 (이 행은 되쓰지 않는다). 사람이 알고 적은 값이 이미 있으면 그대로 |
| `soc_family` | `exynos` · `mediatek` · `qualcomm` · `generic` | Step 2 의 판별 |
| `soc_family_evidence` | 근거 | 같은 판별의 근거 (근거가 없으면 `soc_family` 는 `generic`) |

**`has_super` 는 파이프라인이 되읽지 않는다.** static-analyzer 가 같은 사실을 보고하라는 지시가 있어도
`workflows/pipeline.js` 는 `args.has_super === true` 만 읽어 사다리의 `super_mounted` 칸을 넣고 뺀다
(분석가의 답은 반영되지 않는다). 그래서 이 슬롯이 틀리면 F3 의 등급 서술이 조용히 어긋난다.

**아키텍처 (`arch`).** 입력이 아니라 **도출값**이다 — 스테이지마다 다를 수 있고(첫 스테이지가 AArch32 이고
뒤가 AArch64 인 체인이 있다) 이 스킬이 추측할 근거도 없다. 첫 컨테이너로 도구에 묻는다:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/py.sh" stage_map.py --detect-arch <bootloader_path>
```

종료코드 0 이면 한 줄 JSON `{arch, entry_signature, basis[], confidence}` 이고, `arch` 가 `arm32` · `arm64` ·
`unknown` 이다. 종료코드 2 는 파일을 읽지 못한 것이고 (`unknown` 으로 기록하고 이유를 `arch_basis` 에),
64 는 호출 오류다. **`unknown` 은 정직한 답이고 기본값으로 대신하지 않는다** (기본값(arm64)으로 대신하지 않는다:
잘못 고르면 AArch32 이미지에서도 오류 없이 `exec` 스테이지가 나오고, 머신은 AArch64 전용 템플릿으로 만들어진다).
`arch` 슬롯에 그 값을, `arch_basis` 에 근거를 적고, `STATIC.md` 에 한 줄(`아키텍처 <값> — <시그니처>, <확신>: <근거>`.
`unknown` 이면 `아키텍처 미확정 — Analyze 에서 파이프라인이 다시 도출`)과 `journal.sh <WS> decision 아키텍처 <값> <근거>`
를 남긴다. **여기서 정한 것은 첫 컨테이너의 것뿐이다.** 뒤의 이미지의 아키텍처는 static-analyzer 가 이미지마다
같은 도구로 묻는다.

**`.active`.** `<WORKROOT>/.active` 에 지금 진행하는 워크스페이스 id 를 한 줄로 쓴다 (새로 만들었든 재개든).
`status` 의 "active" 표시와 `export` 의 대상 선택이 읽는 파일이고, 쓰는 곳은 여기뿐이다.

## Step 4 — 파이프라인 호출

```
pipeline.js({
  workdir, model, target: 'F1'|'F2'|'F3',
  bootloader_path, soc_family,
  arch,                     // INPUT.md 의 arch 슬롯 그대로: 'arm32' | 'arm64' | 'unknown'
  has_super,                // INPUT.md 의 has_super 슬롯. 불리언 true | false (문자열은 false 로 읽힌다)
  invoked_with,             // 사용자 입력 원문 — 요약하지 말고 그대로
  plugin_dir: '${CLAUDE_PLUGIN_ROOT}',
})
```

파이프라인이 **커널 자산 적재 → 정적 도출 → 매체 합성 → 머신 생성 → ninja → 회차 루프 → 검증 →
재현 키트**를 끝까지 자율 진행한다. 중간에 멈추지 않는다.

**`arch` 는 INPUT.md 에 기록한 도출값을 그대로 넘긴다.** 기본값이 아니다.

- `arm32` · `arm64`: 파이프라인은 그것을 입력으로 받아 그대로 따르고 `journal.sh decision` 에 "입력으로
  지정"이라고 남긴다 (Step 3 에서 `--detect-arch` 로 도출했다는 근거는 이미 `STATIC.md` · `INPUT.md` 에 있다).
- `unknown`: 파이프라인이 같은 도구(`stage_map.py --detect-arch`)로 다시 도출한다. 그래도 `unknown` 이면
  **기본값이 아니라 임시로** arm64 로 스테이지 지도를 도출해 보고, 진입 시그니처를 찾지 못하면 `BLOCKED_ARCH`
  로 정지하며 `detect-arch` 의 근거를 함께 적는다. 시그니처를 찾으면 계속하고 그 사실을 `decision` 에 남긴다.
- **재개**(INPUT.md 가 이미 있음)에서는 도출을 다시 하지 않고 그 슬롯을 그대로 넘긴다. 도출이 틀렸다고 사람이 판단하면
  INPUT.md 의 `arch` 를 고치고 `arch_basis` 에 사람이 지정했다는 이유를 적은 뒤 같은 명령을 다시 부른다 (`/start` 의 인자는
  등급뿐이다). `BLOCKED_ARCH` 가 선 뒤에 이어서 진행하는 길도 이것이다. 슬롯을 넘길 때는 `journal.sh decision` 에
  `아키텍처 <값> — INPUT.md 의 슬롯 (<arch_basis>)` 로 남긴다.

스테이지별 아키텍처는 이것과 별개로 `stage_map.json` 의 스테이지마다 `arch` 다 (뒤의 이미지는 static-analyzer 가
이미지마다 `--detect-arch` 로 묻는다).

인자 보충. `bl_surface` 는 `shell` · `fastboot` · `none` 이다 (`none` 은 정지가 아니다). **INPUT.md 의
`bl_surface` 가 이 셋 중 하나일 때만 넘긴다.** `unknown` 이면 넘기지 않는다 — 그러면 파이프라인이 "선언 없음"으로 읽고
static-analyzer 가 도출한 표면을 따른다. 선택 인자는 `runtime_round_cap`(기본 120, 런타임 한계. **이번 실행이 도는 회차만
센다** — 재개하면 회차 번호는 그 워크스페이스의 마지막 번호 다음부터 이어서 매겨 이전 로그를 덮지 않는다), `max_exceptions`(기본 0
= 끔, 예외가 이만큼 쌓이면 그 회차를 끊는다), `negative_test`(기본 `true`, 검증 통과 뒤 한 비트를 훼손한 매체로 회차를
한 번 더 돈다 — 비용은 회차 1회 + 매체 복사 + `verify.py` 재측정이다. `false` 이면 보고가 "펌웨어의
검증은 증명되지 않음"이라고 말한다), `input_wait_rounds` · `input_wait_min_polls`(표면이 없을 때
`BLOCKED_NO_INPUT_PATH` 를 세우는 관측 기준).

**사용자에게 끝 보고를 할 때** 결과의 `grade`(예: `F2 (verify_ok 우회 N건)`), `verify_bypass`
(`count` · `unproven`, 하드웨어 해시 우회가 있으면 `hash_engine`), `negative_test`, 그리고 `reached_goals` 와
`passed_over` 를 **따로** 적는다. 루프가 관측 없이 건너뛴 칸은 도달이 아니다. 회차 수는 이번 실행의 것
(`rounds_this_invocation`, 시작 번호 `round_start`)과 워크스페이스 누적(`rounds_run`)을 구분해 적는다.

---

## 등급 — 목표 단계는 도출값이다

스테이지 수는 펌웨어마다 다르므로 고정하지 않는다. `stage_map.json` 이 실행 가능
스테이지를 세고, 그만큼 칸이 생긴 뒤 공통 후단이 붙는다.

| 등급 | 목표 | 뜻 |
|---|---|---|
| **F1** | 스테이지 진입 × N + `<표면>` (있으면) | 부트로더 체인이 진짜로 돈다 |
| **F2** (기본) | F1 + `medium_up` · `partitions` · `verify_ok` · `kernel_entry` · **`kernel_alive`** | **커널이 실제로 실행됨** |
| **F3** | F2 + `userspace` · `partitions_up` (+ `super_mounted`) | rootfs 완주 |

**`kernel_entry` 와 `kernel_alive` 는 다르다.** 앞은 부트로더가 자기 커널 점프 줄(부트로더마다 다른 도출값)을
찍은 것이고, 뒤는 **커널만 낼 수 있는 줄이 어느 관측 채널에서든 확인된 것**이다 (배너
`Linux version` 이 우선이고, 대체 토큰으로 판정하면 "배너 미관측"을 기록한다). **부트로더의
점프 선언만으로 도달로 세지 않는다.**

**표면은 선택 칸이다.** 도출값이 `none` 이면 사다리에서 빼고 `autoboot` 로 기록한다. 입력 없이
커널까지 가는 부트로더가 있기 때문이다. `BLOCKED_NO_INPUT_PATH` 는 회차가 입력을 기다리며
멈춘 것이 **관측됐을 때만** 선다.

**칸 상태**는 `reached` · `reached_bypassed` · `not_reached` 셋이다. `verify_ok` 가 검증
우회에 걸려 있으면 "F2 도달"이 아니라 **"F2 (verify_ok 우회 N건)"** 으로 보고한다.

**F1 은 매체 모델 없이 도달 가능하다.** 첫 스테이지는 핸드오프 슬롯으로 블록을 읽으므로
스토리지 모델이 아직 없어도 걸어간다.

### 커널이 조용하면 커맨드라인부터 본다

부트로더가 기본으로 `console=ram` 을 고르면 **커널이 완벽히 떠도 시리얼에 한 줄도 안
나온다.** 이때 침묵은 실패의 증거가 아니다. static-analyzer 가 `cmdline_plan.json` 에
후보를 도출하고, `build_lu.py` 가 **계획이 이름 붙인 파티션에 UART 조합을 기록**한다. 그 파티션은
계획의 `partition`, 없으면 `source` 가 파티션 이름 하나뿐일 때 그 이름이고, 계획에 둘 다 없을 때만 매니페스트의
`cmdline_partition` 이다 (그것도 없을 때 `param` 이라는 파티션에 쓰는 폴백은 `build_lu.py` 에 `--family exynos` 가 주어졌을 때만 있고
그 이름은 추측이라 `warning_cmdline_target` 으로 알린다. 파이프라인이 항상 `--family` 를 넘긴다). 이건 우회가 아니라 부트로더 자신의 경로를 쓰는 것이다 (어느 파티션이
무엇인지는 펌웨어마다 도출한다. 예: Exynos S-Boot 는 PARAM 파티션을 `setup_param_info` →
`sbl_set_bootargs` 로 읽는다. 이 이름은 한 부트로더의 예이지 규칙이 아니다).
**커맨드라인이 파티션에서 오지 않으면**(부트로더에 내장, 부트 이미지 헤더 등) 쓰지 않고 `warning_cmdline`
으로 이유를 알린다 — 값을 추측해 쓰지 않는다. 커맨드라인이 UART 를 요청하는데도 침묵하는 경우는 UART 가 아니라
**메모리 덤프 채널**(`memdump_plan.json` 이 있을 때)로 판정한다. UART 침묵은 정지의 증거가 아니다.

---

## 정지 조건

| 코드 | 조건 |
|---|---|
| `BLOCKED_VERSION` | 세션이 로드한 플러그인이 최신이 아님 (첫 게이트) |
| `BLOCKED_ENV` | 실행 환경 미비, 또는 환경 매니페스트 불일치 |
| `BLOCKED_ARCH` | 진입 시그니처(GFH 진입 · 페이로드 선두 벡터 테이블 · crt0)를 못 찾음. **아키텍처가 arm32 라는 이유로는 서지 않는다.** 아키텍처 자체가 `unknown` 이었고 임시 arm64 로도 스테이지 도출이 안 되면 그 근거와 함께 선다 |
| `BLOCKED_CARVE` | 컨테이너가 부분 추출 (판정이 `false` 일 때만. 기준이 없는 계열의 `null` 은 정지가 아니다) |
| `BLOCKED_NO_INPUT_PATH` | 회차가 입력을 기다리며 멈췄는데 어느 표면에도 입력 경로가 없음 (정적 도출만으로는 서지 않는다) |
| `BLOCKED_ASSET` | F2 이상인데 파이프라인이 `02_unpacked` 에서 적재한 **뒤에도** 커널 자산이 없음 (패키지에 `boot.img` 가 없거나 추출 실패. F1 로 낮추면 진행 가능) |
| `BLOCKED_KO` | `.ko` 부재이고 커널 빌트인도 아님 (F2 이상에서 static-analyzer 가 `storage_driver` 를 `absent` 로 보고했을 때) |
| `BLOCKED_BUILD` | ninja 실패 |
| `BLOCKED_TEE` | 시큐어월드 — 설계상 범위 밖 |
| `EXHAUSTED` | 시도 소진. **회차 수와 소요 시간은 정지 사유가 아니다** |

정지하면 **`RESUME.md`** 가 자동 생성된다 — 어디까지 갔나(칸 단위), 무엇을 시도했고 각각이 지문을
움직였나, 아직 안 써본 수단, 마지막 회차의 로그 경로(콘솔 · 커널 로그 · 호스트 줄), 재개 명령. 진행 가이드의
**어느 단계인지는 적지 않는다** — 재개하면 가이드의 규칙 1 로 칸에서 다시 판단한다. **정지는 포기가 아니라 인계이며
재개 가능하다.** 재개하면 회차 번호는 마지막 번호 다음부터 이어진다.

---

## 검증 — 게이트 3항

판정을 막는 것은 셋뿐이다. 목적은 하나 — **머신이나 에이전트가 만들어 낸 콘솔이 진짜
부팅으로 읽히지 않게 하는 것.** 검증이 읽는 게스트 콘솔은 **UART 콘솔 + 메모리 덤프 커널
로그**이고, QEMU 호스트 진단 줄은 증거가 아니다.

| # | 게이트 | 무엇을 막는가 |
|---|---|---|
| 1 | 소스 negative | 빌드된 머신 소스가 출력하는 문자열이 콘솔에 나타나면 실패 |
| 2 | 출력 출처 | 콘솔의 **고정 문자열**이 펌웨어 이미지 안에 있어야 한다 |
| 3 | 입력 출처 | 머신이 자기 수신 버퍼를 채우면 실패 (`pmemsave` 외의 모니터 명령도) |

체인 PC 트레이스 · 검증 양방향 · 스토리지 이중 구동 · 우회 기록은 **측정해서 보고만**
하고 도달을 막지 않는다.

판정: **`VERIFIED`(출처 검증 통과)** / **`UNVERIFIED`(출처 검증 실패)**.

**검증 우회 보고는 게이트가 아니지만 판정 문구에 반드시 병기한다.** 펌웨어의 검증 결과를 바꾸는
우회(표지 F)·위조한 매체·이미지 수정이 있으면:

```
VERIFIED (출처 검증 통과) · 검증 우회 N건 · verify_ok: reached_bypassed
```

### 그래도 지키는 것

- **추측 스텁 금지** — 특히 적응형 토글(N회 읽은 뒤 값 변경). 펌웨어를 잘못된 분기로
  보내고 다른 펌웨어에서 재현되지 않는다.
- **우회는 우회로 표기** — `06_machine/bypasses.md` 에 대상·이유·방법·**부작용**.
  부작용 항목은 이후 실행이 정체될 때 가장 먼저 참조된다.
- **도달하지 못한 지점은 그렇게 기록**한다.
- **검증 결과 자체는 위조하지 않는다** — 상태 워드는 바꿔도 반환값과 실패 출력은 둔다.
  **예외는 하나뿐이고 사용자가 아직 승인하지 않은 잠정 예외다:** 해시를 하드웨어 엔진이 계산하는
  펌웨어(static-analyzer 가 `STATIC.md` 에 `hash_engine` 으로 도출한 것)에서 엔진 모델링이 안 될 때의
  비교 패치. 표지 F · 검증 우회 장부 · `reached_bypassed` · 음성 시험을 모두 갖출 때만이고,
  소프트웨어 해시 펌웨어에는 적용하지 않는다 (`CLAUDE.md` §11).
- **우회 기록의 부작용은 비우지 않는다.** `(기록 없음)` 도 무효다.

---

## 구 명령

`rehost-setup` · `rehost-full` 을 **대체**한다. 나뉘어 있던
이유는 펌웨어 인식과 실행이 각각 사용자 결정을 요구했기 때문인데, 지금은 상태에서
도출되므로 가를 이유가 없다. **환경 구축(`init`)만 분리해 남긴다** — 18 분짜리 QEMU
빌드는 실행과 성격이 다르고, 펌웨어가 몇 개든 한 번만 하면 되기 때문이다.

명령은 넷이다: **`init`**(환경 1회) · **`start`**(실행) · **`status`**(조회) · **`export`**(키트).
