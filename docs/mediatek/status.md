# 상태: 수정 항목 현황과 기존 문서 정리

"반영됨 / 구현됨 / 미반영"을 코드로 확인한 결과와, 기존 문서의 낡은 곳을 한곳에 모았다. **이 문서가 구현 현황의 정본이다.** 다른 설계 문서는 설계 시점(`main` `1bb7d05`, v0.27.0)의 사실을 적고, 현황은 이 문서를 가리킨다. 줄 번호는 v0.27.0 기준이다.

| 상태 | 뜻 |
|---|---|
| 반영됨 | 이번 작업 이전부터 저장소에 구현되어 있다 |
| **구현됨** | 이번 작업(0.28.0)에서 구현했고 파일 단위 시험이 있다. **QEMU 종단 실행 증거는 없다** |
| **구현됨 (배선은 §11-A)** | 스크립트·문서는 있고 `workflows/pipeline.js` 와의 연결은 [§11-A](#11-a-workflowspipelinejs-배선)가 추적한다. **연결이 올바르게 동작하는지는 이 문서가 보증하지 않는다** |
| 부분 | 일부만 구현했다. 빠진 것을 비고에 적는다 |
| 미반영 | 구현하지 않았다 |
| 로컬 수정 | 작업 중 어딘가에서 고쳤으나 저장소에는 없다 |
| 하지 않음 | 설계상 의도적으로 구현하지 않는다 |

**요약.** 설계 시점에는 저장소에 반영된 MT 수정이 0건이었다 (마지막 코드 변경 v0.27.0, 2026-09-01). 0.28.0 은 설계 12개 문서의 구현을 넣었다. 구현된 것은 **스크립트·템플릿·지식표·정본 문서와 그 파일 단위 시험**이고, **플러그인이 MT 기기를 처음부터 끝까지 진행한 적은 없다.** 같은 0.28.0 안의 **2차 작업**(감사에서 확인된 항목, §10 의 "2차" 표)이 입력 슬롯표, 아키텍처 도출, 커널 자산 적재, 관측 채널 연결, 하드웨어 해시 선행 조건의 기계 검사를 더했다. 전체 `tests/smoke.sh` 는 최종 점검(2026-10-06)에서 끝까지 돌렸다 ([§10](#10-구현-현황-0280) 끝, [§11](#11-미결)). 그 뒤의 **중립화와 정리**(0.29.0, [§10-3](#10-3-중립화와-정리-0290))는 계열 값이 중립 경로에 기본값으로 박힌 곳과 죽은 코드를 걷어 냈고, 계열이 주어졌을 때 Exynos · MediaTek 실행이 하는 일을 바꾸지 않는 것이 목표였고, 알고 있는 예외는 §10-3 의 표에 적었다 (그 표는 알고 있는 것의 목록이고 완전하다는 보증이 아니다).

---

## 1. 키트 지침(`docs/08` §3)의 수정 항목

| 항목 | 내용 | 상태 | 비고 / 설계 문서 |
|---|---|---|---|
| 3-1 ① | `mediatek.yaml` 체인을 5단계로 (프리로더 → BL31 → TEEGRIS → LK → 커널) | **구현됨** | `profiles/mediatek.yaml` (스테이지 종류와 `origin` 만, 값 없음) → [stage-map](stage-map.md) |
| 3-1 ② | 매체 `hci_kind` 를 DTB·LK 로그로 판정 | **구현됨 (배선은 §11-A)** | `scripts/detect_medium.py` (로그 → DTB 순, 못 정하면 `unknown`). 프로필의 `hci_kind: ufs` 고정은 판정 규칙으로 바뀜. 결과의 자리는 `lu_manifest.json` 의 `medium` 이다 (`stage_map.json` 에는 쓰지 않는다, §11-C C3) → [boot-medium](boot-medium.md) |
| 3-1 ③ | LK → 커널 핸드오프 사실을 프로필에 | 하지 않음 | 값(SMC 번호 등)은 프로필이 아니라 도출 대상이다. `STATIC.md` 에 적는다 |
| 3-1 ④ | 표면 목표를 마일스톤 사다리로 | **구현됨 (배선은 §11-A)** | 정본 `CLAUDE.md` §3 · §10, `agents/static-analyzer.md`, `agents/fault-classifier.md`. 파이프라인 사다리 구성은 [§11-A](#11-a-workflowspipelinejs-배선) → [goals-observation](goals-observation.md) |
| 3-1 ⑤ | `faults_mtk.md` 연결 | **구현됨 (배선은 §11-A)** | `knowledge/faults_mediatek.md` + 프로필 `knowledge:` · `runbook:` + `scripts/family_kit.py`. 프롬프트 주입은 파이프라인 몫 (§11-A A3) → [machine](machine.md) §7, [family](family.md) §5 |
| 3-2 | `stage_map.py` arm32 도출 | **구현됨** | `scripts/stage_map.py` (스키마 v2). **키트의 패치 파일을 입수하지 못한 채 처음부터 다시 구현했다.** 입수되면 대조가 필요하다 ([roadmap](roadmap.md) §3) |
| 3-2 | 로드베이스를 독립된 두 앵커로 교차 확인 | **구현됨** | 같은 파일. 자기재배치 리터럴(+복사 끝 검사)이 한 앵커, 리터럴 풀 착지 또는 GFH 적재 주소가 다른 앵커. 수렴하지 않으면 `state: unconfirmed` |
| 3-2 | MTK 헤더·GFH 처리 | **구현됨** | 같은 파일 (`container` 필드). MTK 헤더, `EMMC_BOOT`(BRLYT 로 확인), GFH(페이로드 기준 위치를 스캔) |
| 3-3 ① | `BLOCKED_ARCH` 를 정지가 아닌 MT 템플릿 분기로 | **구현됨 (배선은 §11-A)** | 정본 문구 변경(`CLAUDE.md` §10)과 `stage_map.py` 종료코드 의미. `pipeline.js` 의 정지와 arm32 빌드 지시 문구는 [§11-A](#11-a-workflowspipelinejs-배선) (A10) → [family](family.md) §6 |
| 3-3 ② | 예외 수 10⁶ 초과 시 조기 종료 | **구현됨 (기본 꺼짐)** | `MAX_EXCEPTIONS` (`scripts/trace_filter.py` · `uart_harness.py` · `run_full.sh`). 켜면 그 회차의 관측기는 마지막 스냅샷을 찍지 못한다 |
| 3-3 ③ | 단계별 실행 시간 한도 | 미반영 | 기본 `TIMEOUT=200` 그대로. 마일스톤 기반 한도는 설계에만 있다 |
| 3-3 ④ | 동시 실행 금지 가드 | 미확인 | 확인하지 않았다 |
| 3-4 | `machine_mtk.c.tmpl` 신설 | **구현됨 (구조만)** | `templates/machine_mixed_arch.c.tmpl` (이름은 계열이 아니라 구조를 따른다). QEMU 10.2.2 헤더에 대한 컴파일만 확인했고 **QEMU 안에서 실행한 적은 없다** → [machine](machine.md) §5 |
| 3-5 | `storage_emmc.c.tmpl`, `fixer-storage` 의 eMMC 정지점 | 부분 | 지식표 구현됨 (`knowledge/faults_storage.md` eMMC 절, `fixers/registry.yaml` 의 `handles` 확장). `storage_emmc.c.tmpl` 은 선택 사항이라 만들지 않았다. 매체가 eMMC 일 때 어느 컨트롤러 템플릿을 쓸지의 분기는 [§11-A](#11-a-workflowspipelinejs-배선) → [machine](machine.md) §8 |
| 3-6 | `fixer-kernel` 런타임 패치, `fixer-secureboot` 정책, `fixer-userspace` | 부분 | `fixer-secureboot` 정책 **구현됨** (`agents/fixer-secureboot.md`, `knowledge/faults_unified.md`). 런타임 패치 엔진은 `machine_mixed_arch.c.tmpl` 안에 있고 **호스트 C 하니스로만 시험했다.** `fixer-userspace` 는 F3 이후라 제외 → [bypass-policy](bypass-policy.md) |
| 3-7 | `knowledge/faults_mtk.md` | **구현됨** | `knowledge/faults_mediatek.md` (7행) → [machine](machine.md) §7 |
| 3-8 ① | `verify.py` 항목 6 에 `mmcblk\d+: p\d+` 추가 | **구현됨** | `scripts/verify.py`. `ufs_controller` 라벨은 커널이 UFS 증거를 낸 때만 붙고 `storage_controller` 키가 종류를 적는다 → [verification](verification.md) |
| 3-8 ② | 항목 2 의 참조 이미지에 압축·파일시스템 속 구성품 포함 | 부분 | `scripts/verify_prep.py`: gzip 커널·램디스크 해제, 큰 파일 조각화. **빠진 것:** super(LP) 에서 system/vendor 추출(e2fsprogs 필요), 램디스크 파일 추출(항목 수만 센다), lz4·zstd 압축 |
| 3-8 ③ | 표 형식 우회 기록을 4항목 형식으로 변환 | 미반영 | 변환 도구는 없다. 대신 기록 규칙·검사가 들어갔다 (`scripts/check_change.sh`, `scripts/verify_gates.py` 의 장부 파서) |
| 3-8 ④ | export 완료 조건("6/6 REAL")을 `verify.py` 구조에 맞춤 | **구현됨** | `skills/export/SKILL.md`: 게이트 3/3 + 목표 마일스톤 + 검증 우회 표기 |
| 3-8 ⑤ | `make_export.sh` 의 `MODE=mtk` | **구현됨** | 이름을 `BUNDLE_FIRMWARE=0` 으로 바꿨다 (계열이 아니라 동작을 따른다). `scripts/make_export.sh` |

## 2. 키트 작업 중 고친 것 중 저장소에 없던 것

| 항목 | 키트 기록 | 저장소 현재 |
|---|---|---|
| arm32 스테이지 도출 | run 19: 실제 LK(`load_base=0x48200000`)와 바이트 단위 일치, `BLOCKED_ARCH` 가 `exit 0` 으로 해소 | **구현됨** (§1 의 3-2). 실제 LK·프리로더 이미지로 도출값을 확인했으나 이미지는 저장소 밖에 있어 저장소 시험은 합성 입력이다 (`SBOOT_FIXTURES` 가 있을 때만 실제 이미지) |
| 머신 템플릿 `.interfaces` 누락 | 키트 PROGRESS 36행에서 발견·수정 | **구현됨**: `templates/machine_full.c.tmpl` 에 `.interfaces = arm_aarch64_machine_interfaces`. 컴파일은 확인했고 **`-M help` 실행은 확인하지 못했다.** `machine_mixed_arch.c.tmpl` 은 키트가 쓴 `aarch64_machine_interfaces` 배열이다 |
| QEMU 코어 패치 | 키트 패치(96줄): 머신 등록, **`cpu.c` 의 `aarch64=false` 제한을 KVM 에만 적용**, 쓰이지 않는 `interrupt_handler` 훅 | **구현됨**: `scripts/patch_qemu_core.py --family exynos\|mediatek\|all` (기본 `exynos` = 기존 동작). `mediatek` 은 `cpu.c` 패치 하나. 적용한 파일은 `$QEMU_SRC/.sboot_touched` 에 적는다. 머신 등록은 `hw/arm/meson.build` 에 `files()` 를 더하는 것으로 컴파일은 됐으나 **최종 링크는 하지 못했다** |
| eMMC 매체 합성 | `mkemmc.py` (GPT + PIT + `boot_para` + 위조 체인), `patch_emmc.py` | 부분: `scripts/build_lu.py` 가 항목별 `kind` · `lba` · `vendor` 와 `--medium emmc` 를 안다. **벤더 구조(PIT, `boot_para`, 위조 체인)는 플러그인이 만들지 않는다** (설계대로 에이전트가 펌웨어별로 도출) |

## 3. 이번에 확정·해소된 사실

설계 시점의 재현 실행(2026-10-05, 키트의 `start.sh` 1회)에서 확정한 사실이다. 0.28.0 구현으로 새로 확정한 것이 아니다.

| 항목 | 이전 상태 | 지금 |
|---|---|---|
| `kernel_alive` 배너(`Linux version`) | 키트 증거 5개 전부 0회 (링 랩) | 재현 실행에서 커널 시각 0.000000 에 관측하나 **두 번째 스냅샷에만** 있다. 링이 한 바퀴 돌기 전에 덤프가 찍혔는지에 달린 것이라 **보장은 아니다** → [goals-observation](goals-observation.md) §8-2 |
| pstore 주소의 도출 근거 | 미확인 (키트 `run.sh` 에 상수만) | 커널 커맨드라인 `ramoops.*` 와 일치 [R] → [goals-observation](goals-observation.md) §8-1 |
| 키트가 쓴 바이너리·소스 | 동일성 미확인 | 두 키트의 SHA-256 일치 |
| 1차 검증의 UNVERIFIED 두 건 | `logging`, `DV6DAB` 문자 분할 리터럴 | 키트 소스에서 해소. **구 `verify.py` 는 여전히 못 잡았고, 0.28.0 의 렉서 게이트가 잡는다** (합성 입력 시험) |
| UART 침묵 | `console=ram` 사례로 설명했던 것 | **정정:** `console=ttyS0` 인데도 침묵한다. 원인 미확인 → [goals-observation](goals-observation.md) §12-2 |
| `surfaceflinger` | 키트: `zygote` 후 약 12초에 시작 | 재현 실행에서 미도달, 원인 미확정. F3 이후라 이번 범위 밖 ([roadmap](roadmap.md) E8) |

## 4. PR #3 (`verify.py` 정규식)

열림(`ghazard8572`, 리뷰·코멘트 없음). **그대로 병합하지 않는다.** 새 거짓 음성(문자 리터럴 `'"'`)과 지수 시간 역추적이 생긴다. 분석과 처분은 [verification](verification.md) §9 에 있다.

**처분 집행:** 병합하지 않았다. 게이트 1 을 렉서로 대체했고(`scripts/verify_gates.py`), PR 의 두 경계 사례와 종결자 없는 입력의 시간 상한(20·2,000·100,000 조각이 시한 안에 끝남)을 회귀 시험으로 채택했다 (`tests/parts/verify_gates.sh`). 작성자에게 코멘트를 남기는 것(roadmap Q9)은 하지 않았다.

## 5. 개선 제안서(`docs/improvement-proposals.md`) 33개 항목

설계 시점: 반영됨 0, 부분 반영 7, 미반영 26. 제안서의 근거 실행(Exynos 9820, 2026-08-31 ~ 09-07)이 v0.27.0 코드로 돌았으므로 미반영이 대부분인 것이 정상이었다. **0.28.0 에서 33개 항목을 다시 집계하지는 않았다** (제안서를 항목별로 대조하지 않았다). MT 설계에 흡수하기로 한 항목 중 이번에 구현에 닿은 것만 적는다.

| 항목 | 이번 구현에서 닿은 부분 | 빠진 것 |
|---|---|---|
| P-2 MMIO 접근 집계 | `machine_mixed_arch.c.tmpl`: 섀도우 창과 catch-all 이 4 KiB 페이지마다 첫 접근을 `ACCESSED` · `UNMODELLED` 로 로그 | 집계형 통계는 없다 (로그만) |
| P-3 폴링 탐지 | 같은 템플릿: 같은 주소 3,000회 연속 읽기에서 `POLL` 로그 | 자동 탐지 후 값 제안은 없다 |
| P-4 실행 시간 관리 | `MAX_EXCEPTIONS` 조기 종료(기본 꺼짐), 적응형 덤프 간격 | 마일스톤 기반 시간 한도 |
| P-5 우회 기계 판독 | 장부의 `메타` 한 줄 · `/* bypass:<id> */` 태그 · 파서 (`verify_gates.py`, `check_change.sh`) | `bypasses.json` 은 만들지 않았다 (마크다운 안의 구조로 둠) |
| P-6 커널 패치 헬퍼 | 템플릿의 런타임 패치 엔진 (대상 빌드 해시 식별, 그룹 원자성, 메모리 덤프 영역 거부) | 호스트 C 하니스 시험뿐. Thumb 2바이트 처리는 확인하지 못함 |
| §8 등급 분기 | 정본 `CLAUDE.md` §3: 표면 선택, `kernel_alive` 일반화, 칸 상태 | 파이프라인 사다리 배선 ([§11-A](#11-a-workflowspipelinejs-배선)) |
| 6-5 `fixer-medium` | 하지 않음 | 매체 변경 경로(build 계층, [boot-medium](boot-medium.md) §6)는 구현하지 않았다 |
| P-1, P-7, 6-3, 6-4, 6-6~6-8, 6-12 외 | 제외 또는 보류 (설계 시점 처분 유지) | |

제안서와 코드가 어긋난 곳:

- **6-5 `fixer-medium`:** 편집 대상(`build_lu.py`)이 `check_change.sh` 의 감시 범위(`06_machine/*.c|*.h`) 밖이라 게이트가 변경을 반려한다 (`check_change.sh:48, :61, :107`). **이번에도 열려 있다.**
- **6-12 "새 fixer 는 파이프라인 코드를 안 고친다":** 틀렸다. `KNOWN_FIXERS` 가 `pipeline.js:161-162` 에 하드코딩되어 있고 `smoke.sh:574-580` 이 고정한다. **정본 `CLAUDE.md` §4 와 `docs/components.md` 는 고쳤다.** 제안서 본문(`docs/improvement-proposals.md`, 추적되지 않는 문서)은 그대로다.

## 6. 현행 코드의 결함 (MT 와 별개로 고칠 후보)

| # | 결함 | 근거 | 영향 | 상태 |
|---|---|---|---|---|
| 1 | `run_full.sh` 의 `WATCH` 가 항상 빈 값 (`base` 는 딕셔너리인데 `isinstance(base, int)` 로 거름). 감시값과 검증값이 다름 | `run_full.sh:164-177`, `stage_map.py:408`, `verify.py:470` | 참고 항목 4 가 모든 SoC 에서 통과 불가 | **구현됨.** `trace_filter.py --stage-map` 이 `entry_pc` 로 감시하고 `verify.py` 가 같은 값을 쓴다. `run_full.sh` 의 인라인 `WATCH` 는 없어졌다 |
| 2 | `pipeline.js:878` 이 `patch_kernel.py` 를 인자 2개로 호출하는데 스크립트는 4개를 요구한다 | `patch_kernel.py:21-22` | F2 이상 Build 단계 실패 가능 (코드 판독, 실행 미확인) | `pipeline.js` 쪽 수정은 §11-A A14 가 추적한다 (스크립트 쪽은 바꾸지 않았다) |
| 3 | `avb_negative.txt` 를 만드는 코드가 없다 | 전수 검색 | 참고 항목 5 가 모든 SoC 에서 통과 불가 | **구현됨 (배선은 §11-A).** `scripts/make_negative_image.py`. 음성 회차를 돌려 콘솔을 `07_logs/avb_negative.txt` 에 두는 것은 파이프라인 몫 (A7) |
| 4 | 통합 경로 `verify_full` 이 `--surface`, `--input-token` 을 읽지 않고 `--verify-ok-token` 은 파이프라인이 넘기지 않는다 | `pipeline.js:1794-1796`, `verify.py:624` | 항목 5 가 기본 토큰 `"verify"` 부분문자열에 의존 | `verify.py` **구현됨** (`--input-token` 이 통합 경로에서도 읽힌다). `--verify-ok-token` 을 넘기는 것은 파이프라인 ([§11-A](#11-a-workflowspipelinejs-배선)) |
| 5 | `find_trace` 가 워크스페이스·회차에 묶이지 않는다 | `verify.py:74-78` | 다른 실행의 트레이스를 집을 수 있음 | **구현됨.** 워크스페이스·회차에 묶고 `~/rehost/_traces` 는 읽지 않는다. 그 대가로 `--trace` 를 넘겨야 항목 4 가 계산된다 ([§11-A](#11-a-workflowspipelinejs-배선)) |
| 6 | `HOST_DIAG` 가 `printf`·`fprintf` 를 면제하나 하니스는 QEMU stdout 전체를 콘솔 파일에 쓴다 | `verify.py:171-173`, `uart_harness.py:154-164` | 게이트 1 우회 가능 | **구현됨.** 면제는 `error_report` 류와 `fprintf(stderr, …)` 만이고 `printf` 는 면제하지 않는다 |
| 7 | `extract_boot_assets.sh` 폴백이 page size 를 `0x28` 에서 읽는다 | `:27` | 헤더 v1 이상에서 어긋남 | **구현됨.** `0x24` 에서 읽고 v3·v4(고정 4096 페이지) 레이아웃과 v2 dtb 추출을 추가 |
| 8 | `static-analyzer.md:127-134` 의 carve 기준(4 MB)이 `carve_disasm.py` 의 arch 별 기준과 다르다 | 문서 대 코드 | 에이전트가 MT 를 carve 로 오판 | **구현됨 (통합 단계 포함).** 프롬프트가 `--arch` 를 쓰도록 고쳤고, 프리로더가 LK 토큰으로 `is_full: False` 가 나오던 것은 `carve_check` 가 컨테이너 헤더도 읽게 해서 닫았다 ([§11-C](#11-c-도구-간-미결-항목) C1). 0.29.0 에서는 기준을 아키텍처가 아니라 계열이 고르고(`--family`), 기준이 없는 계열은 `false` 가 아니라 `null` 이다 ([§10-3](#10-3-중립화와-정리-0290)) |
| 9 | `ufs_controller` 라벨이 eMMC 기기에 "UFS 컨트롤러 미완성"으로 찍힌다 | `verify.py:732-733` | 판정 문구 오류 | **구현됨** |
| 10 | 표면이 `none` 이면 목표 등급과 무관하게 `BLOCKED_NO_INPUT_PATH` 로 정지한다 | `pipeline.js:736-740`, `:145` | MT(autoboot)가 정확히 걸린다 | 정본 **변경됨.** 파이프라인은 [§11-A](#11-a-workflowspipelinejs-배선) |
| 11 | `qemu_abort` 경로가 `round++` 후 `continue` 하는데 루프 머리에서도 증가해 번호를 하나 건너뛴다. 회차 번호가 호출마다 1부터 다시 시작해 스냅샷과 로그가 덮인다 | `pipeline.js:997`, `:934`, `:917` | 기록 유실 | **닫힘 (2차).** `qemu_abort` 쪽은 0.28.0 코드가 이미 루프 머리에서만 번호를 올린다 (이 문서가 뒤처져 있었다). 재개는 워크스페이스의 마지막 회차 번호(`rounds.jsonl` 과 `07_logs` 중 큰 쪽, 음성 시험 9000 번대 제외) 다음부터 이어서 매기고 `runtime_round_cap` 은 이번 실행이 도는 회차만 센다 (`pipeline.js` 의 `roundBaseCmd`, `pipeline_family.sh`) |
| 12 | `registry.yaml` 이 엄격한 YAML 로 파싱되지 않는다 | `:127-133` | 등록표 검사 도구를 만들 때 선결 | **구현됨.** `fixer-general` 블록을 `fixers:` 안으로 옮겼다 (내용 불변). `profiles/generic.yaml` 의 평문 스칼라 둘도 따옴표로 감쌌다 |

## 7. `start`·`init` 와 계열 판별

| 항목 | 설계 시점 | 지금 | 설계 |
|---|---|---|---|
| 계열 판별 | `skills/start/SKILL.md` Step 2 가 매직으로 `soc_family` 를 정함 | 반영됨. 근거를 `INPUT.md` · `STATIC.md` · `journal.sh decision` 에 적도록 **구현됨** (스킬) | [family](family.md) §4 |
| 입력 슬롯표 · `.active` | `INPUT.md` 의 생산자가 없었다 (`start` 는 `soc_family` 만 적고 `status` · `export` 는 `model` · `target` · `build` 를 읽었다). `.active` 도 쓰는 곳이 없었다 | **구현됨 (2차, 스킬 지시).** `start` 가 언팩 뒤에 슬롯표(`model` · `build` · `target` · `bootloader_path` · `has_super` · `arch` · `bl_surface` · `soc_family` 와 각 근거 행)를 쓰고 값마다 출처를 적는다. 출처가 없으면 `unknown`. `.active` 도 쓴다. `status` · `export` 는 슬롯이 없는 옛 워크스페이스에 `PROGRESS.md` 머리말로 대신하고 그렇다고 표시한다. **이 쓰기는 스킬 지시를 읽은 에이전트가 하는 것이라 스크립트가 아니고, `canon.sh` 는 지시 문구의 존재와 코드와의 맞음만 본다** | [family](family.md) §4 |
| 아키텍처 | `arch` 한 값을 입력으로 넘겨 파이프라인 기본값 arm64 가 AArch32 이미지를 오류 없이 읽었다 | **구현됨 (2차).** `stage_map.py --detect-arch`(K1)를 `start` 가 첫 컨테이너로 돌려 슬롯에 근거와 함께 적고 `arm32`·`arm64`·`unknown` 으로 넘긴다. 파이프라인은 명시값을 따르고 `unknown` 이면 같은 도구로 다시 묻고, 그래도 `unknown` 이면 임시 arm64 로 지도를 도출해 시그니처가 없을 때 `BLOCKED_ARCH`(근거 포함)로 선다. 뒤의 이미지는 static-analyzer 가 이미지마다 같은 도구로 묻는다 ([stage-map](stage-map.md) §7) | [stage-map](stage-map.md) |
| 판별 이후 계열별 자료 제공 | `arch` 한 값으로만 갈림 | `scripts/family_kit.py` **구현됨.** 파이프라인이 읽어 주입하는 배선은 §11-A A3 | [family](family.md) §2~§3 |
| 지식표·가이드 전달 경로 | `KNOWLEDGE` 상수 고정, 프로필에 포인터 필드 없음 | 프로필 키 `knowledge:` · `runbook:` **구현됨** (`profiles/*.yaml` 셋 모두). 상수를 구성값으로 바꾸는 것은 파이프라인 ([§11-A](#11-a-workflowspipelinejs-배선)) | [family](family.md) §5 |
| 진행 가이드 (단계 순서) | MT 는 없음 | `knowledge/runbook_mediatek.md` **구현됨** (S0~S9, 2차에서 사다리 순서로 정렬: S4 체인 핸드오프, S5 매체, S6 부트로더, S7 `kernel_alive`, S8 `userspace`, S9 `partitions_up` · `super_mounted`). 이 설계 폴더의 [runbook](runbook.md) 도 같은 번호로 맞췄다. **루프가 이 가이드를 따라 끝까지 돈 적은 없다** | [runbook](runbook.md) |
| MT 참조 예제 | `examples/` 에 Exynos 하나뿐 | `examples/a136u-mt6833/` **구현됨.** `.gitignore` 예외를 넣었다(커밋은 하지 않았다) ([§11-D](#11-d-결정이나-확인이-필요한-것)) | [machine](machine.md) §5 |
| `init` 정리 범위 | 플러그인 캐시와 `__pycache__` 만 | `scripts/clean_env.sh` · `purge_cache.sh` **구현됨** (L1~L4, 표지 규칙) | [init-clean](init-clean.md) §1~§2 |
| 옛 QEMU 재사용, 머신 복사본 누적 | 모두 없음 | 환경 매니페스트(`env_manifest.json`) · `setup_env.sh` · `check_env.sh` · `qemu_tree.sh` **구현됨.** Build 시작 때 `qemu_tree.sh reset` 을 부르는 것은 파이프라인 ([§11-A](#11-a-workflowspipelinejs-배선)) | [init-clean](init-clean.md) |
| 옛 트레이스 오염 | `verify.py` 가 `~/rehost/_traces` 를 읽음 | **구현됨** (§6 의 5). `init` 의 L3 가 1시간 이상 지난 트레이스를 지운다 | [init-clean](init-clean.md) |
| 워크스페이스 버전 표지 | 없음 | `.sboot_version` **구현됨** (`skills/start/SKILL.md`: 새 워크스페이스에만 쓴다) | [init-clean](init-clean.md) §2 |

## 8. 기존 문서 정리

`docs/`, `README.md` 는 `check_release.sh` 의 동작 표면 밖이라 문서만 고칠 때는 버전 상승이 필요 없다. `CLAUDE.md`, `skills/`, `agents/`, `scripts/`, `plugin.json` 은 동작 표면이라 고치면 버전을 올려야 하고, 0.28.0 으로 올렸다. **0.28.0 은 배포되지 않았다** (`origin/main` 은 0.27.0 이었다). 이어진 중립화 정리(§10-3)가 0.29.0 으로 올렸고, 그래서 MediaTek 계열 작업을 처음 담는 배포는 0.29.0 이다.

### 8-1. 문서별 결과

| 문서 | 추적 | 결과 |
|---|---|---|
| `README.md` | O | **갱신함.** 시험 수, 문서 표(`docs/mediatek` 포함), 지원 계열 표(MediaTek 은 가이드 수준), 정지 코드 |
| `docs/components.md` | O | **갱신함.** 검증 표를 게이트 1~3 + 참고 4~7 + 검증 우회 보고로, 새 스크립트·지식표·템플릿, 새 fixer 서술 정정 |
| `docs/onboarding/*` | O | **갱신함.** `02` 정지 코드 표(`BLOCKED_KO` · `BLOCKED_BUILD` 추가)와 arm32·표면·하드웨어 해시, `05` 버전 하드코딩 제거, `01` · `03` · `04` 는 사다리·매체·검증 우회 보고 |
| `docs/bootchain-feasibility.md` | O | **삭제함 (0.29.0).** 폐기된 트랙 1 · 2 구분 위에 쓴 v0.18.0 시점의 기록이다. 더 이상 어느 문서도 가리키지 않고, 지난 판단은 git 기록이 보존한다 |
| `docs/agent-architecture-rationale.md` | **X** | **하지 않음.** 4.4 절 번호가 비어 있고, 끝의 표에 제목이 없고, `fixer-general` 이 언급되지 않는 상태 그대로이며 추적되지 않는다 |
| `docs/improvement-proposals.md` | **X** | **하지 않음.** 상태 열이 없는 72 KB 단일 문서 그대로이며 추적되지 않는다. 상태는 §5 에 모았다 |
| `_design/REDESIGN.md`, `architecture.md`, `redesign_final.md` | X (무시됨) | **하지 않음** (삭제 후보 그대로) |

### 8-2. 정본·코드와 모순되던 곳

| 위치 | 설계 시점의 내용 | 결과 |
|---|---|---|
| `.claude-plugin/plugin.json`, `marketplace.json` | "6/6 honesty verification", "Works across … MediaTek" | **정정함.** 3-gate, MediaTek 은 가이드 수준이고 종단 실행은 아직이라고 밝힘 |
| `docs/components.md` 의 검증 표 | 폐기된 6항목 | **정정함** |
| `CLAUDE.md:132`, `docs/components.md:191` | "새 fixer 는 파일 하나와 등록 몇 줄" | **정정함** (`KNOWN_FIXERS` 하드코딩을 명시) |
| `CLAUDE.md:450` | 디렉터리 도해에 "6항목 측정" | **정정함** |
| `skills/export/SKILL.md`, `skills/status/SKILL.md` | "6/6 REAL" 요구 | **정정함** |
| `scripts/make_export.sh` | 키트 `run.sh` 가 매체를 넘기지 않음 | **정정함** (`-drive` 로 넘긴다. `scripts/make_export.sh`) |
| `agents/fault-classifier.md:120` | "첫 순위 fixer 만 실행" | **정정함** (최대 3명을 차례로 질의) |
| `docs/onboarding/01-rehosting-overview.md:19` | 미모델 주변장치를 접근 시점에 관찰한 창만 모델링 | **정정함** (DTB 블록 섀도우 + 첫 접근 기록) |

## 9. 키트 문서 중 그대로 믿으면 안 되는 것

이 폴더의 설계는 아래를 **사실로 쓰지 않았다.** 키트 문서와 코드·실행 사실의 대조표(이 폴더 전체의 정본)이다.

| 키트 서술 | 사실 |
|---|---|
| 코어 패치가 "SMC shim, `arm_emulate_firmware_reset`, 핸드오프 QEMU 버그 4건 수정"을 포함 | 패치(96줄)에는 `cpu.c` 제한 해제와 쓰이지 않는 `interrupt_handler` 훅뿐이다 |
| 우회 "92건, 모두 4항목 충족" | #65 기록이 변환 중 훼손되었고 22건의 부작용이 "(기록 없음)"이다 |
| `STATIC.md`, `stage_map.json` 에 도출 기록이 있음 | 최종 5단 체인 사실이 한 줄도 없다. `STATIC.md` 는 1회차 상태 그대로다 |
| "GPT 49개 파티션", "회차 49개" | 50개, 50행 |
| `zygote` 반복 재시작 = `surfaceflinger` 크래시 | 재현 실행에서는 `surfaceflinger` 가 시작되지 않았고 원인은 미확인이다 |
| 퓨즈는 `bit0 = ready` 만 (V) | 값 0 때문에 `NS-CHIP`, `sbc_en = 0` 이 관측되어 서명 검증 경로 일부가 꺼진다 ([bypass-policy](bypass-policy.md) §3) |
| 회차 이력이 플러그인 루프의 것 | 50회차 전부 수작업이고 `fault-classifier` 를 거친 회차가 0 이다 |

참조 예제 `examples/a136u-mt6833/` 는 이 대조표를 반영해 머신 소스 맨 위에 경고 블록을 달았고, 기록 `bypasses.md` 의 맨 위에 알려진 문제(#65 훼손, 부작용 없음 22건, 묶인 제목)를 적었다. 키트의 값은 차용하지 않는다.

---

## 10. 구현 현황 (0.28.0)

[roadmap](roadmap.md) §1 의 단계별 구현 위치다. 단계의 설계 내용은 그쪽에 있다. **"구현됨"은 파일 단위 시험을 통과했다는 뜻이다.** 시험은 합성 입력이 기본이고, 실제 MediaTek 이미지는 환경변수로 가리킬 때만 쓰며 저장소에 복사하지 않았다.

| 단계 | 구현된 것 (파일) | 시험 (단독 실행) |
|---|---|---|
| **P0** 선행 결함 | `scripts/trace_filter.py` (`--stage-map`), `scripts/verify.py` (`find_trace` 바인딩, `ufs_controller`), `scripts/extract_boot_assets.sh` (page size), `templates/machine_full.c.tmpl` (`.interfaces`), `agents/static-analyzer.md` (carve `--arch`), `skills/export/SKILL.md`. `pipeline.js` 의 `patch_kernel.py` 호출 인자는 §11-A A14. PR #3 은 병합하지 않고 사례만 회귀 시험으로 채택 | `observe.sh`, `verify_gates.sh`, `machine_tmpl.sh`, `canon.sh` |
| **P1** `init` 정리 | `env_manifest.json`, `scripts/clean_env.sh`, `scripts/qemu_tree.sh`, `scripts/setup_env.sh`, `scripts/check_env.sh`, `scripts/purge_cache.sh`, `scripts/sync_machine.sh`, `skills/init/SKILL.md`. Build 시작의 `qemu_tree.sh reset` 호출은 §11-A A1 | `init_clean.sh` |
| **P2** 계열 판별과 자료 연결 | `scripts/family_kit.py`, `profiles/*.yaml` 의 `knowledge:` · `runbook:`, `scripts/patch_qemu_core.py --family`, `skills/start/SKILL.md` (판별 근거 기록, 2차: 입력 슬롯표 · 아키텍처 도출 · `.active`). `KNOWLEDGE` 구성과 위임 프롬프트 주입은 §11-A A3 | `family_kit.sh`, `machine_tmpl.sh` |
| **P3** 진행 가이드와 지식표 | `knowledge/runbook_mediatek.md`, `knowledge/faults_mediatek.md`, `knowledge/faults_storage.md` (eMMC 절), `profiles/mediatek.yaml`, `fixers/registry.yaml`, 에이전트 프롬프트(`agents/*.md`), `examples/a136u-mt6833/` (`.gitignore` 예외를 넣었고 커밋하지 않았다) | `family_kit.sh`, `machine_tmpl.sh` |
| **P4** 검증 재설계 | `scripts/verify_gates.py` (렉서 게이트, 콘솔 읽기, 참조 집합, 장부 파서, `hash_engine_state`, `address_windows_report`), `scripts/verify.py`, `scripts/verify_prep.py`, `scripts/make_negative_image.py`, `scripts/check_change.sh`, `agents/verifier.md`. 검증 우회 보고와 판정 문구. 0.29.0 에서 옛 `--track` 흐름과 `verify_byte_match.py` 를 없앴다 ([§10-3](#10-3-중립화와-정리-0290)) | `verify_gates.sh` |
| **P5** 관측 | `scripts/memdump_observe.py`, `scripts/run_full.sh`, `scripts/run_round.sh`, `scripts/fingerprint_lib.sh`, `scripts/stop_conditions.py`, `scripts/uart_harness.py`, `scripts/trace_filter.py` (메모리 덤프 채널, 토큰 채널 열, 커널 채널 지문, 적응형 덤프 간격, 게스트 리셋 신호, 2차: 영역 내보내기 · 태스크 형식 파일 · 호스트 줄 항상 분리) | `observe.sh` |
| **P6** 스테이지 지도 | `scripts/stage_map.py` (v2, arm32, 컨테이너 헤더, 두 앵커, 2차: `--detect-arch`), `scripts/carve_disasm.py` (arm32 진입 점수), `scripts/extract_boot_assets.sh` (2차: 비대화형 · 멱등) | `stage_map_arm32.sh` |
| **P7** 부팅 매체 합성기 | `scripts/build_lu.py` (`kind` · `lba` · `vendor` · `--medium` · `lu_provenance.json`, 2차: `warning_medium` · 커맨드라인 대상 파티션), `scripts/detect_medium.py`. **미결:** 매체 변경 경로(첫 회차 로그가 DTB 판정과 달라질 때)는 파이프라인이 build 계층 재생성으로 처리하고 합성 에이전트로만 시험했다. 파이프라인의 `--medium` 전달은 §11-A A11 | `medium.sh` |
| **P8** 머신 골격과 코어 패치 | `templates/machine_mixed_arch.c.tmpl`, `scripts/patch_qemu_core.py` (`mediatek` 세트), 템플릿의 런타임 패치 엔진 | `machine_tmpl.sh` (실제 QEMU 트리는 환경변수로) |
| **P9** 정책·정본 | `CLAUDE.md` §3 · §4 · §7 · §8 · §10 · §11 · §14 · §15, `agents/fixer-secureboot.md`, `knowledge/faults_unified.md`, `skills/*`, `scripts/make_export.sh`, `README.md`, `docs/components.md`, `docs/onboarding/*`, `.claude-plugin/*`, `CHANGELOG.md`, 이 폴더 | `canon.sh` |
| **P10** 자동 경로 종단 시험 | **하지 않음.** 플러그인 `start` 로 A136U 를 처음부터 진행한 적이 없다 | 없음 |

### 10-2. 2차 작업 (같은 0.28.0 안)

감사에서 확인된 항목(입력 슬롯표 · 아키텍처 · 커널 자산 · 관측 연결 · 해시 선행 조건 · 매체 · init)을 영역별로 고쳤다. 영역 사이의 인터페이스는 작업 전에 `K1`~`K10` 계약으로 먼저 정했고(저장소 밖의 작업 문서), 정본은 담당자의 보고가 아니라 코드를 읽고 맞췄다. **이 표의 "구현됨"도 파일 단위 시험을 통과했다는 뜻이고 QEMU 증거는 없다.**

| 영역 | 구현된 것 (파일) | 시험 (단독 실행) |
|---|---|---|
| `init` sudo 사전 점검 | `scripts/setup_env.sh`: apt 가 실제로 필요하고 root 가 아니면 설치·삭제 전에 `sudo -n true`, 실패하면 종료코드 7(`BLOCKED_ENV`)과 없는 패키지만 적은 `apt-get` 줄. `--dry-run` 계획 JSON 의 `apt`. root 는 `sudo` 없이 직접. `skills/init/SKILL.md` | `init_clean.sh` |
| 검증 | `scripts/verify_gates.py` (`hash_engine_state` · 장부 검사 `hash_engine_row_missing` · `address_windows_report`), `scripts/verify.py` (`verify_bypass.hash_engine` · `address_windows` · 참고 8), `scripts/check_change.sh`, `agents/verifier.md` | `verify_gates.sh` |
| 관측 | `scripts/run_full.sh` (`REHOST_MEMDUMP_REGION` 내보내기, `kernel_task_regex.txt`, 호스트 줄을 매 회차 `host_N.txt` 로), `scripts/run_round.sh` · `fingerprint_lib.sh` (`kernel_log` · `host_log`), `scripts/memdump_observe.py` (`region` · `task-regex`), `scripts/make_resume.py` (마지막 회차의 로그 경로) | `observe.sh` |
| 스테이지 지도 | `scripts/stage_map.py --detect-arch`, `scripts/extract_boot_assets.sh` (비대화형 · 멱등 · 종료코드 0~4 · 고정 요약 줄) | `stage_map_arm32.sh` |
| 매체 | `scripts/build_lu.py`: `warning_medium`(매체 종류의 근거가 없을 때), 커맨드라인은 계획이 이름 붙인 파티션에만(`partition` · `offset` · `source` · 매니페스트 `cmdline_partition`, 해당 없으면 `warning_cmdline`) | `medium.sh` |
| 파이프라인 | `workflows/pipeline.js`: 아키텍처 입력 또는 도출, 커널 자산 적재(`stageAssetsCmd`), 회차 번호 재개, `BLOCKED_KO` 방출(분석가의 `storage_driver`), 가이드 · 계열 자료 경로를 절대 경로로, `hash_engine` · 주소 창 표 보고, 관측 스키마의 `kernel_log` · `host_log`, 이미지별 `--detect-arch` 안내 | `pipeline_family.sh` · `integration.sh` |
| 가이드 | `knowledge/runbook_mediatek.md` (사다리 순서로 재정렬), `agents/*.md` (분류기 · supervisor · static-analyzer · fixer 일곱: 장부 규칙 문장, 담당 열 `build`, `hash_engine` 행 정의), `fixers/registry.yaml` 머리말(등록표는 에이전트가 읽고 스크립트가 파싱하지 않으며 `KNOWN_FIXERS` 는 하드코딩), `knowledge/faults_*.md` | `family_kit.sh` |
| 정본 · 스킬 · 키트 | `CLAUDE.md` · `README.md` · `CHANGELOG.md` · `docs/*`, `skills/start` · `skills/status` · `skills/export`, `scripts/make_export.sh` (키트 `run.sh` 가 회차처럼 `REHOST_MEMDUMP_REGION` 을 내보내고 `kernel_task_regex.txt` 를 가져간다) | `canon.sh` |

**시험 수 (단독 실행, 0.29.0 정리 뒤 2026-10-06):** `family_kit` 163 · `init_clean` 184 · `integration` 115 · `machine_tmpl` 153 · `medium` 167 · `observe` 205 · `pipeline_family` 696 · `stage_map_arm32` 250 · `verify_gates` 269 · `canon` 471 (합계 2,673). 정리 전, 0.28.0 2차 작업 뒤의 값은 `family_kit` 133 · `init_clean` 184 · `integration` 104 · `machine_tmpl` 143 · `medium` 141 · `observe` 187 · `pipeline_family` 556 · `stage_map_arm32` 228 · `verify_gates` 261 · `canon` 413 (합계 2,350)이었고, 0.28.0 통합 단계의 값(`family_kit` 74 · `init_clean` 154 · `integration` 70 · `machine_tmpl` 122 · `medium` 87 · `observe` 110 · `pipeline_family` 209 · `stage_map_arm32` 145 · `verify_gates` 157 · `canon` 248, 합계 1,376)에서 늘어난 것은 2차 작업과 정리다. **전체 `tests/smoke.sh` 는 최종 점검에서 끝까지 돌렸다: 2,557 통과 / 0 실패** (0.28.0 통합 단계의 값은 1,534 / 0). 이 값은 0.29.0 정리 전의 것이고, 정리 뒤의 전체 실행은 이 문서를 쓸 때 돌리지 않았다. `tests/uart_harness_test.py` 는 `smoke.sh` 가 부르지 않아 따로 돌렸고 통과했다. 전부 가짜 QEMU 와 합성 입력으로 돈 것이다. `stage_map_arm32` 의 실제 이미지 시험(`SBOOT_FIXTURES`)은 이 환경에서 건너뛰었다 (합성 시험만 수행).

**실행하지 않은 선행 실험 ([roadmap](roadmap.md) §2):** E1~E9 전부 미실행이다. 특히 E2(DXCC 해시 엔진 모델링이 가능한가)가 안 돼서 `CLAUDE.md` §11 의 예외 (a) 단계는 **실현 가능성이 시험되지 않았다.**

### 10-3. 중립화와 정리 (0.29.0)

**원칙.** 플러그인은 순서 · 근거 · 측정을 주는 가이드이고, 펌웨어 하나의 값(주소 · 파티션 이름 · 문자열 · 커맨드라인)을 기본값이나 판정 입력으로 지니지 않는다. Exynos 에만 맞는 논리가 계열 중립 경로에 있어서는 안 된다. 이 정리는 그 원칙에서 벗어난 곳을 걷어 내 플러그인을 작게 만들었다. **계열이 주어졌을 때 Exynos 나 MediaTek 실행이 하는 일을 바꾸지 않는 것이 목표였고**, 알고 있는 바뀐 곳을 아래 표의 "달라지는 동작" 열에 적었다. **그 열은 알고 있는 것의 목록이지 완전하다는 보증이 아니다:** `workflows/pipeline.js` 의 프롬프트 문구와 분기를 이전 판과 줄 단위로 전수 대조하지 않았고, 아래 "일반 fixer 의 빌드 실패 판정"과 "fixer 프롬프트의 구성" 두 행은 검토에서 표 밖의 차이로 발견되어 뒤늦게 더했다. 0.28.0 이 배포되지 않았으므로 이 정리는 같은 개정(0.29.0)이다. **이 표의 "구현됨"도 파일 단위 시험을 통과했다는 뜻이고 QEMU 증거는 없다.**

| 영역 | 구현된 것 (파일) | 달라지는 동작 | 시험 (단독 실행) |
|---|---|---|---|
| 계열별 매체 기본값 | `scripts/build_lu.py --family exynos\|mediatek\|generic`: 벤더 기본 레이아웃 이름(`keystorage` · `param` · `up_param`)과 "`param` 이라는 파티션" 커맨드라인 폴백은 `exynos` 일 때만. 그 밖의 계열은 이름 없는 중립 레이아웃이고 계획 · 매니페스트가 이름 붙인 파티션에만 쓰며 아니면 `warning_cmdline`. 파이프라인이 항상 `--family` 를 넘긴다 (`familyFlag()` 가 프로필에서 읽은 계열을 `exynos` · `mediatek` · `generic` 으로 좁힌다) | `--family` 를 생략하면 예전 동작 그대로이고 결과에 `warning_family: "family not given; Exynos defaults applied"` 가 실린다 | `medium.sh`, `pipeline_family.sh` |
| 계열별 carve 기준 | `scripts/carve_disasm.py --family`: 문자열 · 크기 기준을 아키텍처가 아니라 계열이 고른다 (exynos 는 S-Boot 식 묶음, mediatek 은 LK 식 묶음). 기준이 없는 계열(`generic` 포함)에 컨테이너 헤더 근거도 없으면 `is_full: null` 과 `is_full_note` 이고 `false` 가 아니다. 파이프라인은 `carve_is_full === false` 일 때만 `BLOCKED_CARVE` 이고 `null` 은 "carve undetermined" 로 기록하고 계속한다 (`ANALYST_SCHEMA` 의 `carve_note`) | `--family` 를 생략하면 예전의 ISA 별 기준 그대로. 파이프라인 경로에서는 기준도 컨테이너 헤더 근거도 없는 이미지가 더 이상 `False` 가 되지 않는다 | `stage_map_arm32.sh`, `pipeline_family.sh` |
| 표면 칸의 내장 배너 | `scripts/run_full.sh`: 표면이 shell 이고 `milestone_tokens.txt` 가 없거나 비어 있으면 어떤 배너도 표면 칸을 정하지 않는다. `fingerprint.json` 에 `surface_not_credited: "no derived token file"` 을 쓰고 표준 오류로 알린다 (`observation.json` 으로는 옮기지 않는다, 아래 열린 것). 표면 `none` 은 토큰 파일이 없을 때 아무것도 스캔하지 않는다 | **계열과 무관하게 달라진다.** 이전에는 토큰 파일이 없으면 한 부트로더의 배너(`S-BOOT` 계열 문자열)로 표면 칸을 도달 처리했다 | `observe.sh`, `smoke.sh` 1 |
| 기본 인터럽트 패턴 | `scripts/uart_harness.py`: 도출된 `input_plan.json` 이 없거나 쓸 수 없으면(`bytes` 와 `count` 가 모두 있어야 쓸 수 있다) 인터럽트 패턴을 보내지 않고 `source: "absent"`, `plan_note` 로 이유를 남긴다. 프롬프트가 실제로 나오면 명령은 한 번 보낸다 | **계열과 무관하게 달라진다.** 이전에는 계획이 없으면 CR 세 번이 기본이었다 (한 부트로더의 게이트를 모든 부트로더에 준 것이었다) | `observe.sh`, `integration.sh`, `smoke.sh` 18, `tests/uart_harness_test.py` (`smoke.sh` 가 부르지 않는다) |
| 스토리지 골격 | `templates/storage_hci.c.tmpl` 은 머리 주석이 "Exynos UFS 골격이고 창 이름과 반환값은 도출할 예시"라고 말하고, 항상 준비 · 전부 1 반환은 자리표시자(`HCS_READY_VALUE` 등)가 됐다. 파이프라인은 매체가 UFS 이거나, 미정이면서 계열이 exynos 일 때만 에이전트에게 준다 | eMMC 이거나 계열이 exynos 가 아닌 미정 매체에는 더 이상 제시하지 않는다 | `machine_tmpl.sh`, `pipeline_family.sh` |
| 프로필 | `profiles/generic.yaml` 에서 한 벤더의 힌트(`epbl` · `teegris` · 셸 프롬프트 · `keystorage`)를 뺐다. `exynos.yaml` 은 이미 앞의 셋을 갖고 있었고 `keystorage` 를 더했다 | `generic` 으로 판별된 펌웨어는 그 힌트로 찾지 않는다 | `stage_map_arm32.sh` |
| fixer 공통 규칙 | `workflows/pipeline.js` 의 상수 `FIXER_RULES` 하나가 모든 fixer 가 공유하는 규칙을 담고, 전문가 여섯과 `fixer-general` 의 프롬프트에 붙는다. `agents/fixer-*.md` 는 그 fixer 만의 것과 포인터 한 단락만 남았다 (일곱 파일의 줄 수 889 → 712). fixer 의 JSON 에서 `escalate` · `suspect_prior_bypass` · `bypass_doc` · `category` 를 뺐다 (파이프라인이 fixer 의 답에서 읽지 않았다). 열린 질문은 `no_new_change=true` 와 `rationale` 로 답하고, 반려한 fixer 의 `rationale` 이 다음 static-analyzer 에스컬레이션의 초점으로 간다 (`noteDecline` · `escalationFocus`) | fixer 프롬프트의 규칙 본문이 한 곳에서 오고, 반려 사유가 버려지지 않는다 | `pipeline_family.sh` (`tests/pipeline_sim/scenarios_neutral.js`, `fixer_rules.js`), `family_kit.sh`, `canon.sh` |
| 마지막 수단 fixer 의 검문 | `fixer-general` 의 변경도 전문가와 같은 적용 단계(`applyChange`: `check_change.sh verify`, 위반이면 복원, 동기화, ninja, 적용 또는 철회 기록)를 거친다. `qemu_abort` 경로의 일반 fixer 도 같다. **범위는 다르다 (사용자의 결정, 2026-10-06):** 파이프라인이 `fixer-general` 에게만 `CHANGE_SCOPE=general` 을 주고, 그 범위에서 `check_change.sh` 는 **소스 파일 하나 검사와 `MAX_HUNKS` 검사만 건너뛴다.** 변경 없음 · 우회 기록 4항목 · 쓸 수 있는 기록 · 패치 표 행 대응 · 표지 `F` 해시 우회의 `hash_engine` 행은 전문가와 똑같이 묶는다. 범위 값이 `general` 이 아니면(없거나 다른 값이면) 전문가 범위다 | 이전에는 일반 fixer 의 변경이 `check_change.sh` 없이 셌다. 지금은 검문을 거치되 하나의 일관된 메커니즘이 여러 곳 · 여러 파일에 걸치는 것을 한 건으로 센다 | `integration.sh` 10b (게이트를 직접 돌린다), `pipeline_family.sh` (`scenarios_neutral.js` 의 V3 · V3x 가 emit 된 명령을 실제 `check_change.sh` · `sync_machine.sh` 에 돌린다. 변조 `general-fixer-bypasses-the-gate` · `general-fixer-gets-the-specialist-limits` · `specialist-gets-the-general-scope`) |
| 일반 fixer 의 빌드 실패 판정 | `workflows/pipeline.js` 의 `applyChange`: 정지 조건이 `applied.build_ok === false` 이거나 `(fixer 자신의 build_ok === false && applied.build_ok !== true)` 다. 적용 단계가 잰 `ninja` 결과가 권위이고, fixer 의 자기 보고 `false` 는 측정이 없거나 `null` 일 때만 선다. `qemu_abort` 경로의 일반 fixer 도 같은 단계를 거친다 | **계열과 무관하게 달라진다** (일반 fixer 에 닿는 모든 실행). 이전에는 일반 fixer 가 자기 답에 `build_ok=false` 를 쓰면 그것만으로 `BLOCKED_BUILD` 였고(파이프라인이 잰 빌드 결과가 이 경로에 없었다), `qemu_abort` 경로는 빌드 실패를 아예 보지 않았다. 지금은 측정이 `true` 이면 fixer 가 "내 빌드가 실패했다"고 보고해도 정지하지 않는다. 전문가 경로는 이전처럼 측정값만 본다 | `pipeline_family.sh` (`scenarios_neutral.js` V3. 변조 `general-build-claim-ignored` · `general-build-claim-beats-measurement`) |
| fixer 프롬프트의 구성 | `workflows/pipeline.js` 의 `fixerContext` 하나가 전문가와 일반 fixer 의 프롬프트 앞부분(분류 · 지문 · `Console` · `Summary` · `Full trace` · 도출 사실 · 계열 자료 · 채널 · 원본과 기록 경로 · 정체 때의 "앞선 우회를 의심하라" 줄)을 만든다. 규칙 본문은 `FIXER_RULES` 가 붙인다 | **계열과 무관하게 달라진다.** 전문가 프롬프트에 `Console` · `Summary` · `Full trace` 줄이 더해지고 `Originating exception block` 줄이 빠졌다 (같은 블록은 `Fingerprint` 줄 끝의 `최초 예외 블록:` 으로 여전히 간다). 일반 fixer 는 supervisor 가 올린 `suspect_prior_bypass` 를 받게 됐다. fixer 가 읽는 입력이 바뀌므로 fixer 의 선택이 달라질 수 있고, 그 효과는 측정하지 않았다 | `pipeline_family.sh` (`scenarios_neutral.js` V5. 변조 `general-context-forked` · `specialist-context-forked`) |
| 죽은 흐름 제거 | `scripts/verify.py` 의 옛 `--track` 흐름(`verify_track1` · `verify_track2` · 옛 판정 문구)과 `--bl3`, `scripts/derived_facts.py` · `scripts/static_rotate.py` · `scripts/analyze_run.py` 의 숨은 `--track`, `scripts/make_export.sh` 의 `kboot_*` 글롭을 없앴고 `verify_byte_match.py`(`verify.py` 와 같은 판정을 한다는 서술은 거짓이었다)를 지웠다. `verify_gates.py` 에서 한 벤더의 성분 이름(`ldfw` · `tzsw` · `ACPM`)을 빼고 게이트 2 의 실패 문구를 "같은 UART 를 쓰는 다른 펌웨어 성분"으로 바꿨다 | `--track` · `--bl3` 는 인자 오류(종료코드 2)다. 판정 로직과 JSON 의 키는 그대로다 | `verify_gates.sh`, `smoke.sh` 7 · 11 · 12 |
| 텍스트 중립 | 여섯 fixer · supervisor · static-analyzer · 분류기의 JSON 예는 "모양만" 표시하고 한 기기의 값을 자리표시자로 바꿨다. `knowledge/faults_unified.md` · `faults_storage.md` 의 마일스톤 열은 줄 모양으로 바꿨고, `agents/static-analyzer.md` 의 저장소 절(K4)은 매체 종류(UFS · eMMC · 미정)를 먼저 정한 뒤 호스트 드라이버 이름을 DTB 의 `compatible` 에서 가져온다. `examples/s921n-exynos2400` 은 "값 차용 금지" 표지와 한 기기의 md5 · 파일 크기 · 통신사를 뺀 안내문. `.gitignore` 의 문서 이름을 `/NAME` 으로 고정 | 프롬프트 · 지식표의 문구만 바뀐다 | `family_kit.sh` |
| 문서 | `bootchain-feasibility.md`(폐기된 트랙 1 · 2 구분 위의 v0.18.0 기록. README 의 문서 표가 가리키던 것)를 지웠다. `docs/mediatek/` 의 세 문서가 입력 위치로 적던 `analyze/<기기>.zip` 은 "수작업 키트(저장소에 없다)"로 바꿨다. 정본 §3 · §11 이 한 부트로더의 점프 문자열과 한 벤더의 성분 이름을 일반 정의처럼 적던 것을 "부트로더가 낸 커널 점프 줄(도출값)"과 "같은 UART 를 쓰는 다른 성분"으로 | 문서만 | `canon.sh` |

**열어 둔 것 (의도적).** 감사가 지적했으나 이번에 고치지 않은 것과 그 이유다. 닫을 때는 이 표를 고친다.

| # | 항목 | 왜 두었나 |
|---|---|---|
| L1 | 매체 종류를 정하지 못했을 때의 UFS 기본값(4096 바이트 블록) | `kind` 없는 매니페스트가 v0.27.0 의 이미지와 바이트 단위로 같다는 호환을 `medium.sh` 가 고정한다. 대신 조용하지 않다: 근거 없이 쓰이면 `warning_medium` 이 알린다 |
| L2 | `patch_qemu_core.py` 의 세트 이름이 `exynos` 이고 파이프라인이 `exynos` 가 아닌 계열(혼합 사슬이 아닌 것)에 그 세트를 준다 (`corePatchFamily()`) | 이름이 계열이 아니라 동작(SMC 훅 세 패치)이다. 프로필 키가 그 선택을 담기 전까지 매핑은 `pipeline.js` 의 한 함수에 있다 (코드 주석이 같은 말을 한다) |
| L3 | 정지와 회차 한계(`runtime_round_cap`)의 인계 블록이 `pipeline.js` 에 둘로 중복되어 있다 | 두 블록은 문구와 반환 필드가 다르다 (`tried_changes` · `best_progress` 는 정지 쪽에만 있다). 시험이 각각의 라벨과 결과를 고정한다 (`scenarios_flow.js` 의 Q). 합쳐서 얻는 것은 중복 몇 줄이다 |
| L4 | 분석가 프롬프트(초기 · 에스컬레이션 · 회전)가 서로 닮았으나 합치지 않았다 | 시험이 각 프롬프트의 문구를 고정한다. 합치려면 그 고정을 함께 다시 써야 한다 |
| L5 | `run_full.sh` 의 fastboot 표면 폴백(`fastboot: processing commands` 등 한 부트로더의 문자열 셋) | 이번 정리는 shell 표면만 다뤘고 `smoke.sh` 12b 가 그 폴백을 고정한다. 없애려면 12b 가 토큰 파일을 써야 한다 |
| L6 | `profiles/generic.yaml` 의 남은 Exynos 색 힌트(`tzsw` · `acpm` · `dmc` · `mif` · `following commands` · `board_`) | 감사 목록 밖이었다. 한 줄 고치기라 원하면 같은 방식으로 뺀다 |
| L7 | `knowledge/faults_unified.md` · `faults_storage.md` 에 남은 한 기기의 문자열(`max_gear(%d)` · "power mode" 실패 줄, 16 B + 112 B = 128 B FMP 간격) | 마일스톤 열만 줄 모양으로 바꿨다. 나머지는 그 기기의 사실로 표시되어 있다 |
| L8 | `fixer-el3.md` 와 `fixer-bootflow.md` 가 AArch64 4바이트 인코딩 표와 "원본 4바이트를 읽은 뒤에만 바이트 패치" 문장을 같이 갖는다 | 모든 fixer 가 공유하는 규칙이 아니라 둘이나 셋이 공유한다. 나누려면 두 번째 상수나 지식 파일이 필요하다 |
| L9 | `fixer-secureboot.md` 의 하드웨어 해시 절이 `CLAUDE.md` 의 절 번호를 세 번 인용한다 | 하위 에이전트는 플러그인 정본을 볼 수 없으므로 인용이 아니라 풀어 쓰는 것이 맞다. 그 절은 fixer 별 내용이라 `FIXER_RULES` 로 옮기지 않았다 |
| L10 | `FIXER_RULES` 는 `fixer-general` 에게 `DOC_STYLE` 을 주지 않는다 | 이전에도 일반 fixer 는 `DOC_STYLE` 을 받지 않았다. 주는 것은 동작 변경이라 이번 작업의 범위 밖이다 |
| L11 | `scripts/verify.py` 가 `--pc` 를 받고 무시하며, 호환 재노출(`check_source_negative` · `check_output_origin` · `check_input_origin` · `firmware_images` 등)을 남겼다 | 파이프라인은 더 이상 `--pc` 를 권하지 않으므로 인자는 지워도 된다. 호환 재노출은 `verify_gates.sh` 의 이름 고정 시험이 부른다. 지우려면 그 시험을 함께 고친다 |
| L12 | `scripts/run_round.sh` 가 `surface_not_credited` 를 `observation.json` 으로 옮기지 않는다 | 그 값은 `fingerprint.json` 에만 있다. supervisor 에게 보이려면 관측 스키마와 함께 고쳐야 한다 |
| L14 | 일반 fixer 의 변경이 **정말 한 메커니즘인지**를 기계가 세지 않는다 | 이번 정리의 설계는 일반 fixer 의 변경도 전문가와 같은 검문에 건다고 했고, 그대로 두면 소스 파일 하나 · hunk 3개 상한이 걸려 `agents/fixer-general.md` 규칙 1(한 메커니즘은 여러 곳 · 여러 파일에 걸칠 수 있다)과 부딪친다. 사용자가 그 규칙을 **유지하기로 결정했다** (모든 정지점에 담당 fixer 가 있지 않아서 쓰는 마지막 수단이다). 그래서 파일 · hunk 수는 일반 fixer 에게 세지 않고, 하나의 메커니즘인지는 규칙 1 의 한 문장 설명 요구(프롬프트)와 "지문을 움직이지 못한 변경은 시도로 세지 않는다"(`stop_conditions.py`)가 맡는다. 이것은 결함이 아니라 결정이고, 일반 fixer 를 전문가 한계에 맞춰 조이지 않는다. 이 결정을 되돌릴 때는 `pipeline.js` 의 `gateScope` 한 줄이 아니라 위의 문서와 시험을 함께 고친다 |

## 11. 미결

작성 시점(2026-10-05 19:14 KST)의 저장소를 기준으로 한 목록이었고, **통합 단계(같은 날, 영역별 구현이 끝난 뒤)에서 다시 확인해** 닫힌 것은 "닫힘"으로 표시했다. 항목마다 **확인 방법**을 적었으니 다시 확인하면 된다. 닫힌 항목은 지우지 않는다.

### 11-A. `workflows/pipeline.js` 배선

`pipeline.js` 는 **별도 영역이 병행해서 고쳤다.** **정본(`CLAUDE.md`)이 규칙으로 서술하는 동작 중 이 목록에 달려 있는 것**은 아래 항목이다. 이 표의 마지막 열은 작성 시점의 `grep` 결과였고, 통합 단계에서 `tests/parts/pipeline_family.sh`(합성 에이전트로 파이프라인 전체를 돌리고, 파이프라인이 내보내는 셸 명령을 실제 스크립트에 실행하는 시험) 가 생겨 **연결 코드가 있는지뿐 아니라 그 명령이 실제 스크립트에서 도는지**까지 확인했다. 그래도 **실제 워크플로 런타임과 실제 LLM, QEMU 로 돌린 적은 없다** ([§11-E](#11-e-확인하지-못한-것)).

| # | 요구 | 원천 | 작성 시점 `pipeline.js` |
|---|---|---|---|
| A1 | Build 시작에서 `qemu_tree.sh reset` (종료코드 2 는 `BLOCKED_ENV`), 직접 고친 `meson.build` · `Kconfig` · 머신 `.c` 는 `qemu_tree.sh record`, 재개 때 `env.json` 의 `built_at` 이 더 새로우면 재빌드 | init | `reset`·`record` 토큰 있음. 재빌드 조건(`built_at`)은 확인하지 못함 |
| A2 | 계열 코어 패치 세트: `patch_qemu_core.py --family <계열>` (MediaTek 은 `mediatek`) | machine | 토큰 있음 |
| A3 | `family_kit.py` 를 한 번 읽고 모든 위임 프롬프트에 `Family knowledge:` · `Runbook:` 줄. 오류·`note`·`missing` 은 경고와 `journal.sh decision` | guide | 토큰 있음 (`familyContext()` 를 여러 위임 지점에서 부름. **지점 전수는 확인하지 못함**). 2차: 줄의 경로는 **절대 경로**다 (플러그인 루트를 합친다. 에이전트의 작업 디렉터리는 플러그인 루트가 아니고 `family_kit.py` 의 JSON 은 상대 경로 그대로다). 프롬프트가 읽는 템플릿 · 등록표 경로도 같다 |
| A4 | 표면 칸을 선택으로 (`none` 을 정적 도출 단계에서 `BLOCKED_NO_INPUT_PATH` 로 올리지 않음), 입력 대기 관측 기반 정지 | guide, 정본 | 토큰 있음 (`autoboot`, 입력 대기 회차 수·폴링 수 인자) |
| A5 | `reached_goals` 는 관측한 칸만, 칸 상태 3종, `verify_ok` 가 검증 우회에 걸리면 `reached_bypassed` | 정본 | 토큰 있음 (`passed_over` 포함) |
| A6 | 검증 단계: `verify_prep.py` 선행, `verify.py` 에 `--round` · `--trace` · `--kernel` · `--negative-console` · `--shape-budget` · `--surface` · `--input-token` · `--verify-ok-token` · `--memdump-log` · `--stage-map`, `VERIFIER_SCHEMA` 에 `verify_bypass`, 로그 줄과 verifier 프롬프트에 건수 | verify, observe | 토큰 있음 |
| A7 | 음성 시험 회차: `make_negative_image.py` 로 `fw/lu0_negative.img` 를 만들고 한 회차 더 돌려 콘솔을 `07_logs/avb_negative.txt` 에 둔다 (실제 회차 번호와 겹치지 않게, 원본 매체는 덮지 않는다) | verify | 토큰 있음 (회차 번호 기준 9000 대) |
| A8 | `record.py` 회차 필드에 `fp_klast` · `fp_kuniq` (`kernel_uniq` 가 null 이 아닐 때만), 관측 스키마에 `channels` · `kernel_alive_evidence` · `guest_reset_signal` 등, 게스트 리셋 신호는 `guest_reset_after_jump` 후보로 분류기에, 덤프 유실 보고 | observe | 토큰 있음 |
| A9 | 덤프 영역 도출: 회차 후 콘솔에 pstore 링 이름이 있고 `memdump_plan.json` 이 없으면 `memdump_observe.py derive`, 근거는 `STATIC.md` | observe | 토큰 있음. 2차: 이 자동 도출은 `console_size` 도 찾았을 때만 계획을 쓴다 (링 용량을 추측하지 않는다). 분석가가 쓰는 계획은 위치와 크기만 있으면 되고 용량을 모르면 0 이다 — 둘이 어긋나는 점은 [§11-D](#11-d-결정이나-확인이-필요한-것) D7 |
| A10 | 스테이지 지도 프롬프트: `state` 는 `exec` · `encrypted` · `unconfirmed`, 종료코드 3 만 `arch_supported=false`, `confidence` 의 `derived` · `cross_checked` 는 둘 다 확정, `BLOCKED_ARCH` 문구, `unconfirmed` 는 재도출 에스컬레이션, 이미지별 실행과 순서대로 병합·번호 재부여 | stagemap | 토큰 있음 (병합·재번호는 확인하지 못함). 2차: 이미지마다 `--detect-arch` 로 그 이미지의 `--arch` 를 정하고(`unknown` 이면 두 해석으로 돌려 종료코드 0 인 쪽, 둘 다 0 이면 둘 다 기록하고 미확정), 종료코드 2 는 읽지 못함 · 64 는 호출 오류. 컨테이너의 해석은 분석가가 바꾸지 않는다 |
| A11 | 매체: `detect_medium.py` 결과를 `STATIC.md` 와 `lu_manifest.json` 의 `medium` 에 적고 `build_lu.py --medium` 에 전달. 첫 회차 후 로그로 다시 판정해 달라지면 build 계층 재생성 | medium | 토큰 있음 (재판정 경로는 확인하지 못함) |
| A12 | 하드웨어 해시 분기: 서명 검증 프롬프트의 "무패치 통과" 문구를 `agents/fixer-secureboot.md` 와 같은 분기로 (엔진 모델링 → 라벨 달린 우회 → 정지) | canon | **닫힘 (2차).** 분기 문구가 있고, 분석 프롬프트(항목 7)와 에스컬레이션 프롬프트가 `hash_engine` 행을 쓰라고 시키고 그 모양(`agents/static-analyzer.md` 14d)을 가리킨다. 검증 단계는 `verify_bypass.hash_engine` 과 주소 창 표를 로그와 verifier 프롬프트에 싣는다 |
| A13 | 모든 fixer 위임 프롬프트에 장부 규칙(부작용 비움 금지, `#<id>`, `메타` 한 줄, `/* bypass:<id> */`)을 한 문장으로 | verify, guide | **닫힘 (통합 단계).** 여섯 fixer 에이전트 파일(`fixer-memory` · `-el3` · `-bootflow` · `-storage` · `-kernel` · `-general`)의 규칙 3 이 `fixer-secureboot.md` 와 같은 문장을 갖는다. `check_change.sh` 가 막는 것은 그대로다 |
| A14 | `patch_kernel.py` 호출 인자 4개 (§6 의 2) | 설계 | **닫힘 (통합 단계).** 세 번째 인자는 `kernel_patch_sites.json` 이고 파일이 없으면 호출하지 않는다. `fixer-kernel.md` · `kernel_gates.md` · `faults_unified.md` 가 말하던 "`patch_kernel.py` 의 PATCHES 표"는 코드에 없는 것이라 이 파일 이름으로 고쳤다 |
| A15 | 칸 상태·검증 우회 건수를 `RESUME.md` · 재현 키트 문서 생성 지시에 반영 | 정본 | **해당 없음 / 닫힘.** `RESUME.md` 는 정지 때 쓰이고 그때는 검증 전이라 우회 건수가 없다(칸 상태는 결과의 `rung_states` 에 있다). 재현 키트 README 지시는 건수와 `F2 (verify_ok 우회 N건)` 문구를 요구한다 |
| A16 | 커널 자산(`Image` · DTB · initrd · super)은 사람이 꺼내지 않는다: F2 이상에서 `02_unpacked/boot.img` 가 있으면 파이프라인이 Analyze 앞에서 `extract_boot_assets.sh` 를 부른다 (K8). `assets_ok=false` 는 적재한 뒤에도 없을 때만. 종료코드 4(super 만 실패)는 부분 적재 | stagemap, 감사 | **닫힘 (2차).** `stageAssetsCmd` 가 스크립트를 실제로 돌려 `fw/` 의 내용으로 판정하고(종료코드만으로 판정하지 않는다) 결과를 `decision` 에 남긴다. `static-analyzer.md` 는 더 이상 사용자에게 그 스크립트를 부르라고 하지 않는다 |
| A17 | 아키텍처: `arch` 명시값을 따르고, `absent`·`auto`·`unknown` 이면 `--detect-arch` 로 도출하며 `unknown` 을 기본값으로 대신하지 않는다 (K1, K10) | stagemap, 감사 | **닫힘 (2차).** 임시 arm64 로 지도를 도출해 보고 시그니처가 없으면 근거와 함께 `BLOCKED_ARCH`. **`start` 가 INPUT.md 에 기록해 넘기는 쪽은 스킬 지시다** (위 §7) |
| A18 | 회차 번호 재개 (§6 의 11) | 감사 | **닫힘 (2차).** `roundBaseCmd` 가 `rounds.jsonl` 과 `07_logs` 의 마지막 번호를 읽고, 읽지 못하면 1 부터 시작하며 덮일 수 있다고 알린다 |
| A19 | `BLOCKED_KO` 의 방출기: 분석가가 F2 이상에서 `storage_driver {form, evidence}` 를 보고하고 `form` 이 `absent` 일 때만 서고(모듈 없음 + 빌트인 있음은 정지가 아니다), 정지 메시지가 근거를 싣는다 | 감사 | **닫힘 (2차, 합성 에이전트로만 시험).** 이전에는 정본이 말하는 정지 코드를 세우는 코드가 없었다. 분석가의 `storage_driver` 판단이 실제 펌웨어에서 맞는지는 확인하지 못했다 |
| A20 | 분석가가 보고한 `has_super` 를 사다리에 반영 | 감사 | **열림.** 파이프라인은 `args.has_super === true` 만 읽고 `ANALYST_SCHEMA` 에 그 필드가 없다 (`bl_surface` 는 분석가의 도출을 되읽는다). 그래서 `start` 가 INPUT.md 에 쓴 값이 사다리의 `super_mounted` 칸을 정하고, 그 값이 틀려도 F3 의 등급 서술이 조용히 어긋난다 |

### 11-B. 정본 판단이 필요했던 편차 (이 작업에서 정한 것)

| 편차 | 결정 |
|---|---|
| `check_env.sh` 가 `QEMU` 환경변수를 주면 매니페스트 비교를 건너뜀 (init 영역) | **유지한다.** 시험과 직접 설치를 막지 않기 위해서다. 단 `skipped` 로 보고하고(`CLAUDE.md` §10) `skills/start` 가 `journal.sh decision` 에 남기게 했다. 이 경우 `init` 의 최신 환경 보장은 성립하지 않는다 |
| 설계의 `MODE=mtk` | `BUNDLE_FIRMWARE=0` 으로 구현. 동작을 이름으로 삼았다 |
| `run.sh` 의 `-m` | 이전에는 넘기지 않아 QEMU 기본 메모리로 돌았다. 회차(`run_full.sh`)와 같은 기본 `2G` 를 넘긴다 |
| `run.sh` 의 `-cpu` · `-accel` · 시간 한도 | 리뷰에서 회차와 어긋난 것이 확인되어 맞췄다. `-cpu cortex-a76` 고정은 없앴다 (회차는 주지 않고, 허용하지 않는 머신은 QEMU 가 거부한다. `CPU` 를 명시하고 혼합 머신이 아닐 때만 넘긴다). `handoff_tick` 이 있는 머신은 `-accel tcg,thread=single` (C4 와 같은 이유). 시간 한도는 20초에서 마지막 회차의 `input_summary.json` `timeout_s`, 없으면 `run_full.sh` 의 기본값 200초로 바꿨다. `canon.sh` 가 같은 워크스페이스로 두 스크립트를 모두 돌려 QEMU 인자를 비교한다 |
| 키트 `build.sh` 가 `patch_qemu_core.py` 를 쓰는데 키트에 그 파일이 없었음 | 키트 `scripts/` 에 넣고 `--family` 를 넘긴다. 실패하면 멈춘다 (이전에는 `|| true`) |
| `runbook.md` 규칙 5 가 `unknown` 을 `fixer-general` 로 보냄 | 코드 현실에 맞춰 문서를 고쳤다: `unknown` 은 static-analyzer 로, `fixer-general` 은 전문가가 반려한 뒤에만 |
| `machine.md` §7 의 커널 tick 행이 담당을 `fixer-el3` 으로 | 정본 관례(build 계층 행은 fixer 없음)에 맞춰 고쳤다. 등록은 `registry.yaml` 의 `build_layer` |
| `skills/export` 가 F2 의 최종 칸을 `kernel_entry` 로 적고 있었음 | `kernel_alive` 로 정정 (정본 §3 과 일치) |

### 11-C. 도구 간 미결 항목

각 영역의 구현자가 넘긴 것 중, 작성 시점에 저장소에서 반영되지 않은 것이다.

| # | 항목 | 담당 | 확인 방법 |
|---|---|---|---|
| C1 | ~~프리로더 컨테이너가 arm32 carve 기준에서 `is_full: False`~~ | stagemap, guide | **닫힘 (통합 단계).** `carve_check` 가 컨테이너 헤더(페이로드 크기 필드 · GFH 가 선언한 길이)도 읽는다. 헤더가 확인되고 파일이 그만큼 있으면 `is_full: True`(`is_full_basis: 컨테이너 헤더`). 실제 4 MiB 프리로더는 통과하고, 헤더가 선언한 것보다 짧게 자른 사본은 `False` 다. 단 GFH `file_len` 이 GFH 시작부터의 길이인지는 한 이미지로만 봤다 (잘못 읽으면 기준이 더 엄격해질 뿐 느슨해지지 않는다) |
| C2 | ~~`static-analyzer.md` · `generic.yaml` 이 종료코드 3 과 `unconfirmed` 를 옛 서술로 적음~~ | guide | **닫힘 (통합 단계).** 종료코드 3 은 "진입 시그니처를 못 찾음", `unconfirmed` 는 실행 불가·암호화도 아님, `container.evidence` · `base.anchors` 를 `STATIC.md` 에 옮기기, 이미지별 실행과 `--merge` 를 안내한다 |
| C3 | ~~`stage_map.json` 의 `boot_medium.hci_kind` 를 `detect_medium.py` 결과로 채우지 않음~~ | stagemap | **설계를 바꿔 닫음.** 매체 종류의 자리는 `lu_manifest.json` 의 `medium` · `lu_provenance.json` · `STATIC.md` 이고 읽는 쪽이 전부 거기서 읽는다. `stage_map.json` 에 같은 정보를 한 번 더 두면 출처가 둘이 된다. 설계 문서(`stage-map.md` §3, `boot-medium.md`)를 고쳤다 |
| C4 | ~~혼합 아키텍처 머신에서 `-accel tcg,thread=single` 을 `run_full.sh` 가 넘기지 않음~~ | observe | **닫힘 (통합 단계).** 06_machine 소스에 `handoff_tick` 이 있을 때만 (회차·프로브 모두). 다중 스레드 TCG 의 안전성은 여전히 미확인이라 그것이 이유다 |
| C5 | ~~템플릿에 `gic_redistributor_order` 를 가리키는 주석이 없음~~ | machine | **닫힘 (통합 단계).** CPU 생성 순서를 정하는 함수 위에 정지점 이름과 "재생성으로 순서를 바로잡는다"가 적혀 있다 |
| C6 | ~~템플릿이 내는 호스트 줄 형식이 진행 가이드·분류기에 없음~~ | guide | **닫힘 (통합 단계).** `runbook_mediatek.md` S3 에 형식 목록, `fault-classifier.md` 의 입력 표에 `host_N.txt` 행 |
| C7 | 게이트 1 에 머신 소스의 게스트 메모리 쓰기 지점 정적 검사가 없음 | verify | **부분 닫힘 (통합 단계).** 메모리 덤프 계획이 있으면 게이트 1 의 근거에 `address_space_write` · `cpu_physical_memory_write` 등을 부르는 함수와 줄이 **보고로** 실린다 (통과를 막지 않는다 — 머신은 스테이지를 놓고 벡터 페이지를 채우느라 정당하게 쓴다). 계산된 주소가 보호 영역에 닿는지는 여전히 정적으로 못 본다. verifier 가 읽는다 |
| C8 | ~~`sync_machine.sh` 가 `qemu_targets.txt` 의 줄을 정리하지 않음~~ | init | **닫힘 (통합 단계).** 워크스페이스에 없는 소스의 줄은 동기화 때 뺀다. 같은 때 `machine_full.c` 가 `hw/arm/<기계>.c` 로 매핑되지 않던 것도 고쳤다 (Build 는 그 소스를 그 이름으로 복사하라고 하는데 동기화는 `machine.c` · `machine_kernel.c` 만 그 이름으로 찾았다) |
| C9 | 매체가 eMMC 일 때 쓸 컨트롤러 골격이 없다 (`storage_hci.c.tmpl` 은 UFS 전용). 에이전트가 지식표만 보고 MSDC 모델을 쓴다 | machine | **열림.** 파이프라인의 Build 프롬프트는 UFS 템플릿을 매체가 UFS 이거나 (미정이면서 계열이 exynos) 일 때만 내놓고 eMMC 에는 쓰지 않도록 말한다 (0.29.0, [§10-3](#10-3-중립화와-정리-0290)). 골격은 만들지 않았다 (값을 모르는 채 구조만 쓰면 추측이 되고, 실제 MSDC 로 시험할 수단이 없다) |
| C10 | 게이트 2 의 줄 형태 비교가 전체 참조 집합(수 GB)에서 시간 예산(120초) 안에 끝나는지 측정하지 않았다 | verify | **열림.** 실제 이미지로 측정 필요 |
| C11 | ~~`verify_gates.py` 에 보안 상태 토큰이 하드코딩~~ | verify | **닫힘 (통합 단계).** 스크립트에서 모두 뺐다. 토큰은 static-analyzer 가 도출하는 `status_tokens.txt` 와 `--status-token` 에서만 오고, 파일이 없으면 보고가 "도출된 토큰이 없어 찾지 않았다"고 말한다. 그 대가로 **자동 보고가 이전보다 약해졌다** (설계 `verification.md` §7 은 도출 없이도 이 문자열을 자동으로 싣는다고 적었다) — 벤더 문자열을 코드에 넣지 않는 규칙이 우선한다 |
| C12 | `scripts/derived_facts.py` 가 `hash_engine` 행을 새 사실로 세지 않는다: 에스컬레이션이 해시 계산 위치만 도출해 "도출된 정지점" 표에 줄을 늘리지 않으면 "새 사실 0" 이고, 정체와 fixer 소진이 겹치면 `EXHAUSTED` 로 읽힐 수 있다. 같은 파일의 `OWNER` 정규식은 K6(여섯 fixer 이름 또는 `build`)보다 넓다 (`rebuild` 와 `fixer-*` 전부를 받는다) | pipeline, guide | **열림.** 담당은 스크립트. 실제 정체 실행에서 확인하지 못했다 |
| C13 | ~~`agents/static-analyzer.md` 14a 의 `cmdline_plan.json` 예가 `partition` · `offset` 키를 말하지 않고 `source` 의 값으로 "PARAM partition" 을 보여 준다. 파이프라인 프롬프트는 이미 `partition` 을 요청한다~~ | medium, guide | **닫힘 (0.29.0 최종 점검).** 14a 의 계획 예에 `partition` · `offset` 이 있고 `source` 는 명령줄을 읽는 코드 경로를 적는 자유 서술이다. `tests/parts/family_kit.sh` 가 예의 키가 파이프라인 프롬프트와 같다는 것과, 예의 `partition` 이름에 `build_lu.py` 가 쓰고 자리표시 이름이면 쓰지 않고 `warning_cmdline` 을 낸다는 것을 고정한다 |
| C14 | ~~`knowledge/runbook_mediatek.md` S7 과 `agents/static-analyzer.md` 는 커널 태스크 정규식이 "각 커널 줄의 시작에 맞춰진다"고 쓰나 코드는 줄 텍스트(타임스탬프 뒤)의 처음 64자에서 고정하지 않고 **검색**한다 (`memdump_observe.py` 의 `task_of`). 파이프라인 프롬프트는 맞게 쓴다~~ | observe, pipeline, guide | **닫힘 (0.29.0 최종 점검).** `knowledge/runbook_mediatek.md` 와 `agents/static-analyzer.md` 가 정규식을 줄 텍스트의 처음 `TASK_WINDOW` 자 안에서 **검색**하고(`^` 로 고정할 수 있다) 첫 캡처 그룹이 태스크라고 쓴다. `tests/parts/family_kit.sh` 가 `memdump_observe.py` 의 `task_of` 를 직접 불러 문서의 서술과 코드의 동작이 같다는 것을 고정한다 |
| C15 | 템플릿의 `REHOST-RX` 줄은 `rehost: ` 접두가 없고 진행 가이드 S3 와 가이드 시험이 그 사실에 기댄다 | guide, machine | 참고. 줄을 `HOST_LOG` 로 돌리면 둘 다 고쳐야 한다 |
| C16 | `scripts/static_rotate.py` 는 오래된 `### round N` 하위 절을 보관 파일로 옮길 때 담당 열이 있는 정지점 행만 본문 표로 올렸다 (최종 점검 전). 해시 계산 위치를 묻는 에스컬레이션은 정지점 행이 아니라 `hash_engine` 행 하나를 그 하위 절에 쓰므로(에스컬레이션 프롬프트는 "행은 하나 더"라고만 하고 절을 지정하지 않는다), 그 행과 같은 곳에 쓴 주소 창 표가 STATIC.md 에서 사라졌다. 리뷰가 재현했고(396 KB 기록, 둘째 하위 절의 행) canon 8b 의 합성 기록도 같다: `verify_gates.py` 의 `hash_engine_state` 가 회전 전 `hardware`, 회전 뒤 `absent` 였고, 다음 표지 `F` 해시 우회는 "STATIC.md 에 해시가 하드웨어 엔진에서 계산된다는 행이 없습니다" 로 반려됐다 | pipeline, guide, 스크립트 | **부분 닫힘 (최종 점검 2026-10-06): ①·③ 닫힘, ② 열림.** ① `scripts/static_rotate.py` 가 보관할 하위 절의 `hash_engine` 행(표 · 한 줄 형태)과 주소 창 표를 `verify_gates.py` 의 같은 파서로 읽어 본문으로 그대로 옮긴다 (파일 순서 유지: 마지막 행이 이긴다. 정지점 표는 머리 줄이나 담당 열이 있는 첫 표로 찾아 옮겨 온 표가 끊지 않는다). ③ `tests/parts/canon.sh` 의 canon 8b 가 ①을 시험하고 통과한다 (되돌린 사본에서는 실패한다). **② 는 열려 있다:** 에스컬레이션 프롬프트(`pipeline.js`)와 `agents/static-analyzer.md` 14d 가 행을 `## 도출된 정지점` 절 **위의** 자기 절 `## 해시 계산 위치` 에 쓰라고 해야 한다 (14d 의 예시는 `## 해시 계산 위치` 를 최상위 제목으로 보여 주면서 어디에 쓸지는 말하지 않는다. 파일 끝에 덧붙이면 뒤에 덧붙는 하위 절이 그 절 밑으로 들어가 정지점 행이 읽히지 않게 된다). `tests/parts/family_kit.sh` 가 14d 의 예시 블록을 그대로 읽으므로 바꿀 때 함께 고친다. 닫는 확인: 새 시험이 그 지시를 잡는다 |

### 11-D. 결정이나 확인이 필요한 것

| # | 항목 | 현재 |
|---|---|---|
| D1 | ~~`examples/a136u-mt6833/` 가 `.gitignore` 에 걸려 추적·배포되지 않는다~~ | **닫힘 (통합 단계).** `!examples/a136u-mt6833` 예외를 넣었다. 커밋은 하지 않았다 |
| D2 | [roadmap](roadmap.md) §4 의 Q1 · Q2 · Q3 · Q5 · Q7 · Q10 · Q11 · Q13 은 **권고대로 적용했으나 사용자가 명시적으로 답한 기록이 없다.** Q4(게이트 2 상한) · Q8 · Q9 · Q12 는 열려 있다 | 사용자 확인 대기 |
| D3 | 엄격 모드(검증 우회 필요 시 정지): 선택 경로(`start` 인자 등)와 정지 코드 이름이 없다. 정본에는 "설계에만 있다"고 적었다 | 열림 |
| D4 | `docs/agent-architecture-rationale.md` · `docs/improvement-proposals.md` 를 갱신해 추적할지 (§8-1) | 열림 |
| D5 | 키트 `08_docs/` 자료의 입수 (roadmap Q8) | 열림 |
| D6 | 정본 §11 하드웨어 해시 예외의 선행 조건 (`STATIC.md` 에 static-analyzer 가 쓰는 `hash_engine` · `hardware` 행) | **일부 닫힘 (2차).** 행의 **유무와 모양**은 `check_change.sh` 가 확인한다 (`verify_gates.py` 의 `ledger_issues` · `hash_engine_state`, 문제 종류 `hash_engine_row_missing`, 시험 `verify_gates.sh`): 이번 회차에 새로 쓰거나 고친 표지 `F` 해시·다이제스트·서명 우회(종류 `M` 제외)에 `0x` 근거가 있는 `hardware` 행이 없으면 종료코드 2 로 반려한다. **열려 있는 것 셋:** ① 행을 누가 썼는지 — `fixer-secureboot` 프롬프트로만 집행한다 (회차 스냅샷과 비교하는 방법은 같은 회차의 분석가 에스컬레이션이 스냅샷 뒤 · 변경 검문 앞에 행을 덧붙이므로 정당한 행을 반려하게 되어 쓰지 않았다). ② (a) 의 실현 불가 — 기계가 못 하고 verifier 가 `이유` 를 읽어 보고한다. ③ 어휘가 좁다 — `HASH_WORDS`(hash · digest · signature · rsa · sha · 해시 · 다이제스트 · 서명)가 없는 기록(`avb` · `memcmp` · 잠금 값 · 롤백 인덱스)은 행을 요구하지 않는다 (정당한 상태 워드 우회를 막지 않으려는 선택). Q3 이 답을 받기 전까지 예외는 정본에서 **잠정**이다 |
| D7 | 링 용량(`console_size`)이 없는 메모리 덤프 영역 | 분석가가 쓰는 계획과 `memdump_observe.py` 는 위치와 크기만으로 계획을 받고(용량 0 = 영역 전체를 링으로 가정, 덤프 간격이 길어짐), 파이프라인의 회차 후 자동 도출은 용량도 찾았을 때만 계획을 쓴다 (`pipeline_family.sh` 가 그 결정을 고정한다). 어느 쪽이 맞는지는 실제 기기에서 정한다. **열림** |

### 11-E. 확인하지 못한 것

- **QEMU 에서 실행한 것이 없다.** 모니터 클라이언트(`memdump_observe.py`)는 가짜 HMP 서버로만 시험했고, 혼합 아키텍처 머신 템플릿은 컴파일만 했고, `cpu.c` 패치가 TCG 의 AArch32 CPU 생성을 실제로 열어 주는지는 바이너리를 만들어 보지 못했다 (작업한 macOS 의 SDK 로는 QEMU 10.2.2 의 `hw/display/apple-gfx.m` 을 빌드하지 못해 전체 링크를 하지 못했다).
- 실제 Linux·WSL 에서 `setup_env.sh` 로 QEMU 를 내려받아 빌드하는 전 과정, GNU tar 에서의 `qemu_tree.sh`, Windows 브리지의 인자 변환은 확인하지 못했다.
- arm32 도출은 **한 기기의 이미지 둘(LK, 프리로더)** 로만 확인했다. 임계값(복사 끝 허용 오차 192 B, 리터럴 풀 적중 8 이상, 대조 비율 3배)은 그 이미지와 합성 입력으로 맞춘 값이다. 프리로더의 두 번째 앵커는 `jump_literal` 경로 하나로 약하다. 헤더 레이아웃은 참조 이미지에서 읽은 것이지 규격과 대조한 것이 아니다.
- 프리로더의 진입 PC: GFH 가 선언한 PC(`0x201000`)의 워드가 0(ARM 의 `andeq`, 사실상 nop)이라 구현은 앞의 0 워드를 건너뛰어 설계값 `0x201004` 에 맞춘다. 실제 BROM 이 선언 PC 로 점프하고 그 인출을 관측한다면 한 워드 차이가 난다.
- 메모리 덤프 채널: 커널 줄의 `[pid:comm]` 접두 형식은 **한 커널**의 로그로만 확인했다 (작업 폴더의 `kernel_task_regex.txt` 로 바꿀 수 있고 환경변수 `KERNEL_TASK_REGEX` 가 명시적 덮어쓰기다). 링이 한 바퀴 돌 때 잘리는 한 줄은 복구하지 못한다. 샘플링 기본값(바닥 2초, 천장 12초, 안전계수 0.5)은 실측하지 않았다. 게스트 리셋 판정은 합성 호스트 줄로만 시험했고 설계의 가설(점프 직후 리셋)은 그대로 미검증이다.
- 게이트 1 의 한계: 호출을 가로지르는 문자열 조립(`uart_puts("# "); uart_puts("OK")`), 문자 하나씩 출력, 런타임에 풀리는 문자열, 계산된 pstore 주소, 소스 밖에서 정의된 매크로는 따라가지 못한다 (verifier 가 읽는다).
- `init` 의 pip 최소 버전(`capstone` 5.0.0 등)은 개발 환경의 한 버전에서만 확인한 하한이다. `meson` 하한은 QEMU 10.2.2 의 `meson.build` 요구와 대조하지 못했다.
- 이 작업이 만든 문서의 시험(`canon.sh`)은 문서 사이의 정합성과 문구 존재, 그리고 문서가 코드의 어느 표식에 기대는지만 본다. 서술이 **옳은지**는 시험이 보장하지 않는다.
- `--detect-arch` 의 패턴 임계(16회, 우연 확률의 16배)는 **실제 AArch32 이미지 둘과 합성·무작위 입력**으로 맞췄고 **실제 AArch64 부트로더로는 맞추지 못했다.** 이 환경에서는 실제 이미지 시험(`SBOOT_FIXTURES`)을 돌리지 못했다. `unknown` 이 정직한 답이라 틀린 이름을 대기보다 모른다고 하는 쪽으로 기울어 있다.
- **`INPUT.md` 슬롯표와 `.active` 는 스킬 지시를 읽은 에이전트가 쓴다.** 쓰는 스크립트가 없고 시험은 지시 문구가 코드의 동작(`pipeline.js` 가 `arch` · `has_super` 를 읽는 방식)과 맞는지만 본다. 에이전트가 실제로 그 표를 올바르게 쓰는지는 확인하지 못했다. `scripts/analyze_run.py` 는 슬롯 `soc` · `bootloader` 를 읽는데 `start` 는 `soc_family` · `bootloader_path` 로 쓴다 (그 행은 조용히 빠진다).
- 파이프라인의 새 경로(아키텍처 도출, 커널 자산 적재, 회차 번호 재개, `BLOCKED_KO` 방출, `hash_engine` 보고)는 **합성 에이전트와 실제 스크립트로만** 시험했다. 실제 워크플로 런타임 · 실제 LLM 으로는 돌리지 않았다.
- `init` 의 sudo 사전 점검은 가짜 `sudo` · `apt-get` · `dpkg-query` 로 시험했고, 실제 스크립트를 macOS 에서 `--dry-run` 으로 한 번 돌려 종료코드 7 을 확인했다 (그 환경에는 `dpkg-query` 가 없고 `sudo` 가 비밀번호를 요구했다). 실제 Linux 에서 apt 설치까지 간 경로는 확인하지 못했다.
- 키트 `run.sh` 의 `REHOST_MEMDUMP_REGION` · `KERNEL_TASK_REGEX` 전달은 환경을 그대로 찍는 가짜 QEMU 로만 시험했다 (`canon.sh`). 실제 머신이 그 값을 읽고 쓰기를 거부하는지는 QEMU 로 보지 못했다 (머신 템플릿의 파서는 `cc` 로 컴파일해 `region` 이 내는 문자열을 먹여 보았다고 보고됐다).
