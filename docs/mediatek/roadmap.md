# 로드맵

구현 순서, 선행 실험, 입수가 필요한 자료, 사용자가 결정할 것을 모은다. 크기는 상대 표기(소·중·대)이며 시간 추정은 하지 않았다 (근거가 없다).

**이 문서는 순서·선행·결정을 담고, 구현 현황은 담지 않는다.** 각 단계가 어디까지 구현되었는지는 [status](status.md) §10, 남은 것은 [status](status.md) §11 이 정본이다 (같은 사실을 두 문서에 적지 않는다).

## 1. 구현 순서

| 단계 | 내용 | 문서 | 선행 | 크기 | 성격 |
|---|---|---|---|---|---|
| **P0** | **MT 와 무관한 선행 결함 수정**: 감시 PC 버그, `patch_kernel.py` 호출 인자, 템플릿 `.interfaces`, `extract_boot_assets.sh` page size 오프셋, `static-analyzer.md` carve 기준, `ufs_controller` 라벨, `find_trace` 바인딩, export 문구. PR #3 은 병합하지 않고 사례만 회귀 시험으로 채택 | [status](status.md) §6 | 없음 | 소 | 코드 |
| **P1** | **`init` 정리와 환경 매니페스트**: L1~L3 정리, `env_manifest.json`, `init --clean`, `--wipe-workspaces`, Build 시작 시 QEMU 트리 복원 | [init-clean](init-clean.md) | 없음 | 중 | 코드 |
| **P2** | **계열 판별과 자료 연결**: 프로필의 `knowledge:`·`runbook:` 필드, `KNOWLEDGE` 상수의 계열별 구성과 프롬프트 주입, `BLOCKED_ARCH` 의미 변경, 계열별 코어 패치 세트 | [family](family.md) §5~§6 | 없음 | 중 | 코드·프롬프트 |
| **P3** | **진행 가이드와 지식표** (MT 지원의 중심): `knowledge/runbook_mediatek.md`, `faults_mediatek.md`, `faults_storage.md` 의 eMMC 절, `profiles/mediatek.yaml` 개정, `examples/a136u-mt6833/` | [runbook](runbook.md), [machine](machine.md) §7, [family](family.md) §7 | P2 | 중 | 문서·지식 (코드 적음) |
| **P4** | **검증 재설계**: 게스트 콘솔 정의, 게이트 1 렉서, 게이트 2 판정 기준, 게이트 3 확장, 검증 우회 보고, 참고 4~7, 게이트 모듈 분리 | [verification](verification.md) | P0 | 대 | 스크립트 |
| **P5** | **관측**: 메모리 덤프 채널, 토큰 채널 열, 커널 채널 지문, 적응형 덤프 간격, 게스트 리셋 신호 | [goals-observation](goals-observation.md) | P0 | 중 | 스크립트 |
| **P6** | **스테이지 지도**: arm32 도출(키트 패치 입수), `origin`·`arch` 스키마, 두 앵커 교차, 컨테이너 헤더 파싱 | [stage-map](stage-map.md) | 자료 입수(§3), P2 | 대 | 스크립트 |
| **P7** | **부팅 매체 합성기**: eMMC 판정 규칙, 매니페스트 `kind`, 변경 경로(build 계층) | [boot-medium](boot-medium.md) | P6 | 중 | 스크립트 |
| **P8** | **머신 골격과 코어 패치**: `machine_mixed_arch.c.tmpl`(구조만), `cpu.c` 제한 해제, 런타임 패치 장부 형식(엔진은 첫 구현에서 한 기기로 시험), `STATIC.md` 의 "주소 창" 표와 첫 접근 기록 (2차: 표의 유무와 열은 `verify.py` 가 참고 지표로 보고) | [machine](machine.md) | P2, P6 | 중 | 템플릿 |
| **P9** | **정책·정본**: 사다리 개정, 우회 정책, `CLAUDE.md` 개정 | [goals-observation](goals-observation.md), [bypass-policy](bypass-policy.md) | 결정(§4) | 중 | 정본 |
| **P10** | **자동 경로 종단 시험**: 플러그인 `start` 로 A136U 를 처음부터 진행하고 키트(수작업)와 대조 | 전체 | P1~P9 | 대 | 시험 |

**P3 이 MT 지원의 중심이다.** 플러그인이 기기마다 맞춤 코드를 담는 것이 아니라, 에이전트가 올바른 순서로 해결해 나가도록 가이드를 주는 것이 목적이다. P4~P8 은 가이드가 부르는 **측정 스크립트와 구조 골격**이다.

### 마일스톤

| 목표 | 필요한 단계 |
|---|---|
| **F1** (스테이지 진입) | P2, P3, P6, P8 (+ P1 으로 깨끗한 환경) |
| **F2** (`kernel_alive`) | + P5, P7, P4 (정직한 판정) |
| **F3** (`userspace`, `partitions_up`) | + 가이드 S8 · S9 |

병행: P1, P2, P4, P5 는 서로 독립이다. P0 → P4 는 P4 의 시험이 P0 의 수정된 감시값을 쓰기 때문이다.
**P0, P1, P4 는 MT 가 없어도 Exynos 에 가치가 있다.** 이 셋만 먼저 해도 옛 환경 사용과 `verify.py` 의 알려진 구멍이 닫힌다.

0.28.0 은 P0~P9 를 한 번에 구현했다. 마일스톤 표의 **F1 · F2 · F3 은 아직 어느 것도 이 플러그인의 자동 경로로 도달한 적이 없다** (P10 미실행).

0.28.0 은 배포되지 않았고, 구현 뒤에 **중립화와 정리**가 이어져 0.29.0 이 되었다. 단계 순서와 선행 관계는 바뀌지 않았다 (번호를 다시 매기지 않았다). 한 기기의 값이 계열 중립 경로에 기본값으로 박힌 곳을 걷어 내고 죽은 코드를 지운 일이라 새 단계가 아니다. 무엇을 걷어 냈고 어떤 감사 항목을 일부러 열어 두었는지(매체 미정일 때의 UFS 기본값, 패치 세트 이름 `exynos`, 정지와 회차 한계의 인계 중복, 닮았지만 시험이 고정한 분석가 프롬프트)와, 사용자가 유지하기로 한 `fixer-general` 의 범위(하나의 일관된 메커니즘이면 여러 곳 · 여러 파일을 한 회차에 고친다. 검문의 파일 · hunk 검사만 건너뛴다)는 [status](status.md) §10-3 이 정본이다.

## 2. 선행 실험

설계의 가설을 구현 전에 확인한다. 모두 키트와 Docker 환경에서 가능하며 플러그인 코드를 수정하지 않는다. **0.28.0 은 이 실험을 하나도 돌리지 않고 구현했다** ([status](status.md) §10). 그래서 E1(F2 가 이미지 수정 없이 도달하는가)과 E2(DXCC 모델링 가능성)의 답에 기대는 설계(`bypass-policy` §3-2 (a), `boot-medium` §5 규칙 1)는 가설인 채로 구현에 들어갔다.

| # | 실험 | 확인하는 것 | 크기 |
|---|---|---|---|
| E1 | `patch_emmc.py` 단계를 건너뛰고(원본 vendor 이미지) 재현 | **F2 가 이미지 수정 없이 도달하는가** ([boot-medium](boot-medium.md) §5 규칙 1) | 소 (이미지 생성 1분 + 부팅 13분) |
| E2 | DXCC 해시 엔진 모델링 타당성: LK 의 SMC `0x8200010b~0f` → BL31 → DXCC 레지스터 프로토콜을 로그·디스어셈블로 도출하고 해시를 계산할 수 있는지 | **검증 우회 없이 `verify_ok` 가 가능한가** ([bypass-policy](bypass-policy.md) §3-2 (a)) | 대 |
| E3 | CFQ 패치 3건(#114, #117, #118)을 제거하고 재현 | 증상 패치였는가 (DMA 버그의 증상 가능성) | 소 |
| E4 | 같은 환경에서 **N회 반복**(예: 10회)해 `kernel_alive` 도달률과 초기 정지 빈도 측정, 정지 시 `0x10007514` 읽기가 점프 직후 나타나는지 확인 | 재현율(키트 기록 12회 중 9회)과 **게스트 리셋 가설** ([goals-observation](goals-observation.md) §12-1) | 소~중 |
| E5 | UART 침묵 원인 조사: 커널 DT 의 uart 노드 상태, 8250/MTK UART probe 로그, UART 모델 확장 | 커널이 `ttyS0` 를 요청하고도 침묵하는 이유 | 중 |
| E6 | `-d int,in_asm` 트레이스를 켠 벽시계와 `trace_filter.py` 처리량 측정 | 시간 예산 ([goals-observation](goals-observation.md) §11) | 소 |
| E7 | AArch32 상태에서 `-d int` 가 `ESR/FAR/ELR` 형식을 그대로 내는지 확인 | `fingerprint_lib.sh` 정규식이 AArch32 에서 동작하는가 | 소 |
| E8 | `surfaceflinger` 미도달 원인 | 키트 설명이 재현되지 않았다. **F3 이후라 우선순위 낮음** | 중 |
| **E9** | **옛 환경 재현**: 옛 `~/qemu-build` 를 남겨 둔 채 `init` → `start` 를 돌려 어떤 경로로 옛 것이 쓰이는지 확인 | [init-clean](init-clean.md) §1 의 목록이 전부인지 | 소 |

## 3. 입수가 필요한 자료

| 자료 | 위치 | 이유 |
|---|---|---|
| `08_docs/stage_map_arm32_patch.py` | 사용자의 MT 작업 폴더 (키트 zip 에 없음) | arm32 도출의 **구현 실물**. 없으면 P6 는 키트 기록과 디스어셈블 근거만으로 다시 구현해야 한다 |
| `08_docs/ARM32_ATTEMPT.md`, `PRELOADER_V2_BRINGUP.md` | 〃 | 키트 문서가 인용하는 도출 근거 (프리로더 로드베이스, 헤더, SMC) |
| `08_docs/fdt_entry0.dts` | 〃 | `dtb_blocks` 표의 원본 DTB. 생성 절차 복원 |
| `bypasses_v1_archive.md` | 〃 | 폐기된 v1 우회 #1~#29 (실패 사례로 가치) |
| 키트에 동봉되지 않은 Ghidra 프로젝트 | 〃 | 진입점·앵커 도출의 증거 |

없어도 설계는 유효하다. 그 경우 해당 부분은 "구현 미확인", "도출 근거 부족"으로 표시한다. **펌웨어(AP/BL tar)는 플러그인에 포함하지 않는다** (저작권, 4.9 GB). 참조 예제에는 머신 소스와 입력 설명만 넣는다.

0.28.0 은 이 자료를 **입수하지 못한 채** 구현했다 (arm32 도출은 실제 LK·프리로더 이미지와 디스어셈블 근거로 다시 구현). 입수 여부는 [status](status.md) §11-D 가 정본이다.

## 4. 사용자가 결정할 것

| # | 질문 | 권고 | 영향 문서 | 0.28.0 의 적용 |
|---|---|---|---|---|
| ~~Q6~~ | ~~arm32·혼합 아키텍처를 플러그인 안에 구현할 것인가~~ | **결정됨:** 펌웨어를 받은 시점(`start`)에 계열을 판별해 계열 자료를 제공한다 | [family](family.md) | 결정됨 (구현) |
| Q1 | 표면 `none` 의 정지를 **정적 도출에서 관측 기반으로** 옮겨도 되는가 | 예. 아니면 MT 자동 진행은 불가능 | [goals-observation](goals-observation.md) | 권고대로 적용 (사용자 답 없음) |
| Q2 | `verify_ok` 가 `reached_bypassed` 일 때 "F2 (우회 N건)"으로 보고하는 것을 허용하는가 | 허용, 우회 건수를 병기 | [goals-observation](goals-observation.md) | 권고대로 적용 (사용자 답 없음) |
| Q3 | **검증 우회 정책**: DXCC 모델링(E2) 시도 후 불가하면 (b) 우회 + 라벨을 기본으로 하고 (c) 정지를 옵션으로 둘 것인가 | (a) → (b) → (c) 순 | [bypass-policy](bypass-policy.md) | (a) → (b) 순서를 정본에 **잠정**으로 적용 (사용자 답 없음, 규칙의 완화이므로 답이 필요하다). 선행 조건의 기계 검사는 **행의 유무와 모양만** 구현됨 (`check_change.sh`, 누가 썼는지와 (a) 의 실현 불가는 확인하지 않음, [status](status.md) §11-D D6). (c) 엄격 모드는 구현하지 않음 (D3) |
| Q4 | 게이트 2 의 판정 기준: 미발견 형태 분류별 상한으로 바꿀 것인가 (현행 단어 98%) | 예. 구체 상한은 시험 후 정함 | [verification](verification.md) | **열림.** 구현은 보고까지만 하고 상한을 두지 않았다 |
| Q5 | 참고 5(검증 양방향)를 게이트로 승격할 것인가 | 승격하지 않고 검증 우회 보고의 입력으로 | [verification](verification.md) | 권고대로 적용 (승격하지 않음) |
| Q7 | `CLAUDE.md` 개정과 그에 따른 **버전 상승**을 허용하는가 | 허용. 아래 §5 목록 | 전체 | 권고대로 적용 (0.28.0) |
| Q8 | §3 의 자료(수작업 키트(저장소에 포함되지 않는다)의 `08_docs/` 등)를 구해 줄 수 있는가 | 가능하면 P6 전에 | [stage-map](stage-map.md) | **열림** |
| Q9 | PR #3 작성자(`ghazard8572`)에게 피드백 코멘트를 남길 것인가 | 남긴다. 병합하지 않는 이유(새 거짓 음성, 지수 시간)와 사례를 첨부 | [verification](verification.md) §9 | **열림.** 아무것도 남기지 않았다 |
| **Q10** | `init` 이 환경 매니페스트 불일치를 감지하면 **18분짜리 QEMU 재구축을 자동으로** 하는 것을 허용하는가 | 허용하되 시작 전에 알린다 | [init-clean](init-clean.md) §3 | 권고대로 적용 (시작 전에 알림) |
| **Q11** | **작업 기록(`rehost_workspaces/<id>/`)은 기본 보존**하고 `--wipe-workspaces` 를 명시했을 때만 지우는 것에 동의하는가 | 동의. 지우기 전에 목록·크기를 출력하고 아카이브 이동을 우선 | [init-clean](init-clean.md) §2 | 권고대로 적용 (삭제가 아니라 `_archive` 로 이동) |
| **Q12** | "Windows 시작 폴더"를 **세션을 연 폴더(`CLAUDE_PROJECT_DIR`)** 로 이해한 것이 맞는가 (Windows 의 `shell:startup` 이 아니라) | 맞다면 그대로 | [init-clean](init-clean.md) §7 | **열림.** `<cwd>/rehost_workspaces` 로 구현 |
| **Q13** | 수동 키트를 `examples/a136u-mt6833/` 참조 예제로 플러그인에 넣어도 되는가 (펌웨어 제외, 머신 소스 129 KB 와 설명만) | 허용. 폐기된 Exynos 예제처럼 "값 차용 금지" 경고를 단다 | [machine](machine.md) §5 | 구현했고 `.gitignore` 예외를 넣었다 (커밋은 하지 않았다) ([status](status.md) §11-D D1) |

## 5. 정본·프롬프트·코드 개정 목록 (Q7 승인 시)

정본(`CLAUDE.md`)과, 정책이 박혀 있는 프롬프트·파이프라인·지식표를 함께 적는다. 정책을 정본에서만 바꾸면 에이전트 프롬프트가 옛 정책으로 계속 동작한다.

Q7 은 권고대로 적용해 0.28.0 으로 올렸다 (0.28.0 은 배포되지 않았고, 이어진 정리가 0.29.0 으로 올려 그것이 MediaTek 작업을 처음 담는 배포다). **행별 반영 여부는 [status](status.md) §8 · §10 · §11-A 가 정본이다** (`workflows/pipeline.js` 를 가리키는 행은 배선 미결이 있다).

| 위치 | 내용 |
|---|---|
| `agents/fixer-secureboot.md:12-23`, `workflows/pipeline.js:678-684`, `knowledge/faults_unified.md:129-130` | "검증은 무패치로 통과해야 한다, 패치하면 주장을 잃는다" 전제를 **하드웨어 SHA 경우로 분기** ([bypass-policy](bypass-policy.md) §3-2, §8) |
| `scripts/check_change.sh:84-103` | 장부 행 ↔ 기록 1:1 대응 검사, "(기록 없음)" 반려 |
| `workflows/pipeline.js:161-162`, `tests/smoke.sh:574-580`, `fixers/registry.yaml` | `KNOWN_FIXERS` 고정. 새 fixer 대신 기존 fixer 의 `handles` 확장으로 처리하면 `registry.yaml` 만 수정 ([machine](machine.md) §7) |
| `skills/export/SKILL.md:19, :128`, `skills/status/SKILL.md:24, :47, :61` | "6/6 REAL" 완료 조건을 "게이트 3/3 + 목표 마일스톤 + 검증 우회 표기" 로 ([verification](verification.md) §8) |
| `agents/static-analyzer.md:127-134` | carve 기준이 `--arch arm32` 를 쓰도록 ([stage-map](stage-map.md) §6) |
| `scripts/patch_qemu_core.py` | 계열별 패치 세트. MT 는 `cpu.c` 의 `aarch64=false` 제한 해제 ([machine](machine.md) §3) |
| `skills/init/SKILL.md`, `scripts/purge_cache.sh`, `scripts/setup_env.sh`, `scripts/check_env.sh`, `scripts/sync_machine.sh`, 신설 `env_manifest.json` | `init` 정리와 환경 매니페스트, Build 시 QEMU 트리 복원 ([init-clean](init-clean.md) §9) |
| `skills/start/SKILL.md` Step 2 | 판별 결과와 근거를 `INPUT.md`·`STATIC.md` 에 기록 ([family](family.md) §4) |
| `workflows/pipeline.js:166-167`, `:1460`, `agents/fault-classifier.md:25`, `fixers/registry.yaml`, `profiles/*.yaml` | 지식표 상수를 프로필 기반 구성으로, 분류기·fixer·static-analyzer·supervisor 프롬프트에 같은 목록 주입 ([family](family.md) §5) |
| `profiles/mediatek.yaml`, 신설 `knowledge/runbook_mediatek.md`, `knowledge/faults_mediatek.md` | MT 진행 가이드와 지식표 ([runbook](runbook.md)) |

정본:

| 위치 | 내용 |
|---|---|
| `CLAUDE.md` §3 | 표면 칸을 선택 칸으로, `kernel_alive` 일반화, 칸 상태 3종, 계열 판별과 자료 묶음 |
| `CLAUDE.md` §4 | "새 fixer 는 파일 하나와 등록 몇 줄" 서술 정정 (`KNOWN_FIXERS` 하드코딩) |
| `CLAUDE.md` §7 | 우회 기록 메타 한 줄, 부작용 비움 금지 |
| `CLAUDE.md` §10 | `BLOCKED_NO_INPUT_PATH` 감지를 관측 기반으로, `BLOCKED_ARCH` 의 의미 변경 |
| `CLAUDE.md` §11 | 검증 우회 보고, "반환값·실패 출력은 둔다"의 하드웨어 SHA 예외, 도달 서술 규칙 |
| `CLAUDE.md` §14 | `init` 의 정리 범위, `--clean`, `--wipe-workspaces`, 환경 매니페스트 |
| `CLAUDE.md:450` | "verdict_script.json 6항목" 오기 정정 |
| `.claude-plugin/plugin.json:3` | "6/6 honesty verification" 정정, MediaTek 지원 서술을 실제 상태에 맞게 |

## 6. 위험

| 위험 | 내용 |
|---|---|
| 일반성 미검증 | 이 설계는 **한 기기**(MT6833, Samsung)에서 도출했다. A(MT 일반) 49건의 일반성, eMMC 판정 규칙, SMC 번호, 진행 가이드의 단계 순서 등은 다른 MT SoC 에서 확인하지 않았다. 가이드는 "일반 후보"다 |
| 자동 경로 대조군 부재 | 키트 50회차가 전부 수작업이고 `fault-classifier` 를 거친 회차가 0 이다. **플러그인 루프가 AArch32 에서 동작하는 증거가 없다** (E7). 가이드가 에이전트를 올바른 순서로 이끄는지는 P10 에서 처음 확인된다 |
| 가이드화의 한계 | 수동 진행의 `manual` 17건(18%)과 `none` 6건(6%)은 가이드가 있어도 에이전트가 풀지 못할 수 있다. 이 경우 `EXHAUSTED` 로 근거와 함께 정지·인계하는 것이 정상 동작이다 ([family](family.md) §7-4) |
| 증거 한계 | 키트의 도출 근거(Ghidra, gdb)가 키트에 없어 "디스어셈블로 도출했다"는 서술의 대부분은 문서 서술 수준이다 |
| 재현성 | 초기 정지 12회 중 3회(원인 미확정). 키트 문서의 `surfaceflinger`·`zygote` 시간이 재현되지 않았다 (호스트 부하 영향 미확인) |
| 범위 팽창 | 키트의 G1~G9(코프로세서, GPU, TEE, 서명, 8코어)를 이번 범위에 넣지 않았다. F3 이후는 정의하지 않는다 ([goals-observation](goals-observation.md) D5) |
| 환경 삭제 | `init` 이 지우는 것은 표지가 있는 것뿐이다. 표지 없는 옛 QEMU 는 지우지 않고 보고한다. L4(작업 기록)는 기본 보존이다 |
