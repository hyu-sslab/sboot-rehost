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

**요약.** 설계 시점에는 저장소에 반영된 MT 수정이 0건이었다 (마지막 코드 변경 v0.27.0, 2026-09-01). 0.28.0 은 설계 12개 문서의 구현을 넣었다. 구현된 것은 **스크립트·템플릿·지식표·정본 문서와 그 파일 단위 시험**이고, **플러그인이 MT 기기를 처음부터 끝까지 진행한 적은 없다.** 전체 `tests/smoke.sh` 도 이번 구현에서 돌리지 않았다 ([§10](#10-구현-현황-0280) 끝, [§11](#11-미결)).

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
| 8 | `static-analyzer.md:127-134` 의 carve 기준(4 MB)이 `carve_disasm.py` 의 arch 별 기준과 다르다 | 문서 대 코드 | 에이전트가 MT 를 carve 로 오판 | **구현됨 (통합 단계 포함).** 프롬프트가 `--arch` 를 쓰도록 고쳤고, 프리로더가 LK 토큰으로 `is_full: False` 가 나오던 것은 `carve_check` 가 컨테이너 헤더도 읽게 해서 닫았다 ([§11-C](#11-c-도구-간-미결-항목) C1) |
| 9 | `ufs_controller` 라벨이 eMMC 기기에 "UFS 컨트롤러 미완성"으로 찍힌다 | `verify.py:732-733` | 판정 문구 오류 | **구현됨** |
| 10 | 표면이 `none` 이면 목표 등급과 무관하게 `BLOCKED_NO_INPUT_PATH` 로 정지한다 | `pipeline.js:736-740`, `:145` | MT(autoboot)가 정확히 걸린다 | 정본 **변경됨.** 파이프라인은 [§11-A](#11-a-workflowspipelinejs-배선) |
| 11 | `qemu_abort` 경로가 `round++` 후 `continue` 하는데 루프 머리에서도 증가해 번호를 하나 건너뛴다. 회차 번호가 호출마다 1부터 다시 시작해 스냅샷과 로그가 덮인다 | `pipeline.js:997`, `:934`, `:917` | 기록 유실 | 미반영 (MT 와 무관) |
| 12 | `registry.yaml` 이 엄격한 YAML 로 파싱되지 않는다 | `:127-133` | 등록표 검사 도구를 만들 때 선결 | **구현됨.** `fixer-general` 블록을 `fixers:` 안으로 옮겼다 (내용 불변). `profiles/generic.yaml` 의 평문 스칼라 둘도 따옴표로 감쌌다 |

## 7. `start`·`init` 와 계열 판별

| 항목 | 설계 시점 | 지금 | 설계 |
|---|---|---|---|
| 계열 판별 | `skills/start/SKILL.md` Step 2 가 매직으로 `soc_family` 를 정함 | 반영됨. 근거를 `INPUT.md` · `STATIC.md` · `journal.sh decision` 에 적도록 **구현됨** (스킬) | [family](family.md) §4 |
| 판별 이후 계열별 자료 제공 | `arch` 한 값으로만 갈림 | `scripts/family_kit.py` **구현됨.** 파이프라인이 읽어 주입하는 배선은 §11-A A3 | [family](family.md) §2~§3 |
| 지식표·가이드 전달 경로 | `KNOWLEDGE` 상수 고정, 프로필에 포인터 필드 없음 | 프로필 키 `knowledge:` · `runbook:` **구현됨** (`profiles/*.yaml` 셋 모두). 상수를 구성값으로 바꾸는 것은 파이프라인 ([§11-A](#11-a-workflowspipelinejs-배선)) | [family](family.md) §5 |
| 진행 가이드 (단계 순서) | MT 는 없음 | `knowledge/runbook_mediatek.md` **구현됨** (S0~S9) | [runbook](runbook.md) |
| MT 참조 예제 | `examples/` 에 Exynos 하나뿐 | `examples/a136u-mt6833/` **구현됨.** `.gitignore` 예외를 넣었다(커밋은 하지 않았다) ([§11-D](#11-d-결정이나-확인이-필요한-것)) | [machine](machine.md) §5 |
| `init` 정리 범위 | 플러그인 캐시와 `__pycache__` 만 | `scripts/clean_env.sh` · `purge_cache.sh` **구현됨** (L1~L4, 표지 규칙) | [init-clean](init-clean.md) §1~§2 |
| 옛 QEMU 재사용, 머신 복사본 누적 | 모두 없음 | 환경 매니페스트(`env_manifest.json`) · `setup_env.sh` · `check_env.sh` · `qemu_tree.sh` **구현됨.** Build 시작 때 `qemu_tree.sh reset` 을 부르는 것은 파이프라인 ([§11-A](#11-a-workflowspipelinejs-배선)) | [init-clean](init-clean.md) |
| 옛 트레이스 오염 | `verify.py` 가 `~/rehost/_traces` 를 읽음 | **구현됨** (§6 의 5). `init` 의 L3 가 1시간 이상 지난 트레이스를 지운다 | [init-clean](init-clean.md) |
| 워크스페이스 버전 표지 | 없음 | `.sboot_version` **구현됨** (`skills/start/SKILL.md`: 새 워크스페이스에만 쓴다) | [init-clean](init-clean.md) §2 |

## 8. 기존 문서 정리

`docs/`, `README.md` 는 `check_release.sh` 의 동작 표면 밖이라 문서만 고칠 때는 버전 상승이 필요 없다. `CLAUDE.md`, `skills/`, `agents/`, `scripts/`, `plugin.json` 은 동작 표면이라 고치면 버전을 올려야 하고, 0.28.0 으로 올렸다.

### 8-1. 문서별 결과

| 문서 | 추적 | 결과 |
|---|---|---|
| `README.md` | O | **갱신함.** 시험 수, 문서 표(`docs/mediatek` 포함), 지원 계열 표(MediaTek 은 가이드 수준), 정지 코드 |
| `docs/components.md` | O | **갱신함.** 검증 표를 게이트 1~3 + 참고 4~7 + 검증 우회 보고로, 새 스크립트·지식표·템플릿, 새 fixer 서술 정정 |
| `docs/onboarding/*` | O | **갱신함.** `02` 정지 코드 표(`BLOCKED_KO` · `BLOCKED_BUILD` 추가)와 arm32·표면·하드웨어 해시, `05` 버전 하드코딩 제거, `01` · `03` · `04` 는 사다리·매체·검증 우회 보고 |
| `docs/bootchain-feasibility.md` | O | 유지 (역사 기록) |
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
| **P2** 계열 판별과 자료 연결 | `scripts/family_kit.py`, `profiles/*.yaml` 의 `knowledge:` · `runbook:`, `scripts/patch_qemu_core.py --family`, `skills/start/SKILL.md` (판별 근거 기록). `KNOWLEDGE` 구성과 위임 프롬프트 주입은 §11-A A3 | `family_kit.sh`, `machine_tmpl.sh` |
| **P3** 진행 가이드와 지식표 | `knowledge/runbook_mediatek.md`, `knowledge/faults_mediatek.md`, `knowledge/faults_storage.md` (eMMC 절), `profiles/mediatek.yaml`, `fixers/registry.yaml`, 에이전트 프롬프트(`agents/*.md`), `examples/a136u-mt6833/` (`.gitignore` 예외를 넣었고 커밋하지 않았다) | `family_kit.sh`, `machine_tmpl.sh` |
| **P4** 검증 재설계 | `scripts/verify_gates.py` (렉서 게이트, 콘솔 읽기, 참조 집합, 장부 파서), `scripts/verify.py`, `scripts/verify_prep.py`, `scripts/make_negative_image.py`, `scripts/verify_byte_match.py`, `scripts/check_change.sh`, `agents/verifier.md`. 검증 우회 보고와 판정 문구 | `verify_gates.sh` |
| **P5** 관측 | `scripts/memdump_observe.py`, `scripts/run_full.sh`, `scripts/run_round.sh`, `scripts/fingerprint_lib.sh`, `scripts/stop_conditions.py`, `scripts/uart_harness.py`, `scripts/trace_filter.py` (메모리 덤프 채널, 토큰 채널 열, 커널 채널 지문, 적응형 덤프 간격, 게스트 리셋 신호) | `observe.sh` |
| **P6** 스테이지 지도 | `scripts/stage_map.py` (v2, arm32, 컨테이너 헤더, 두 앵커), `scripts/carve_disasm.py` (arm32 진입 점수), `scripts/extract_boot_assets.sh` | `stage_map_arm32.sh` |
| **P7** 부팅 매체 합성기 | `scripts/build_lu.py` (`kind` · `lba` · `vendor` · `--medium` · `lu_provenance.json`), `scripts/detect_medium.py`. **미결:** 매체 변경 경로(첫 회차 로그가 DTB 판정과 달라질 때)는 파이프라인이 build 계층 재생성으로 처리하고 합성 에이전트로만 시험했다. 파이프라인의 `--medium` 전달은 §11-A A11 | `medium.sh` |
| **P8** 머신 골격과 코어 패치 | `templates/machine_mixed_arch.c.tmpl`, `scripts/patch_qemu_core.py` (`mediatek` 세트), 템플릿의 런타임 패치 엔진 | `machine_tmpl.sh` (실제 QEMU 트리는 환경변수로) |
| **P9** 정책·정본 | `CLAUDE.md` §3 · §4 · §7 · §8 · §10 · §11 · §14 · §15, `agents/fixer-secureboot.md`, `knowledge/faults_unified.md`, `skills/*`, `scripts/make_export.sh`, `README.md`, `docs/components.md`, `docs/onboarding/*`, `.claude-plugin/*`, `CHANGELOG.md`, 이 폴더 | `canon.sh` |
| **P10** 자동 경로 종단 시험 | **하지 않음.** 플러그인 `start` 로 A136U 를 처음부터 진행한 적이 없다 | 없음 |

**시험 수 (단독 실행 통과):** `family_kit` 74 · `init_clean` 154 · `integration` 70 · `machine_tmpl` 122 · `medium` 87 · `observe` 110 · `pipeline_family` 209 · `stage_map_arm32` 145 · `verify_gates` 157 · `canon` 248 (합계 1,376). 전체 `tests/smoke.sh` 는 통합 단계에서 돌려 **1,534 통과 / 0 실패**였다 (0.27.0 은 210개였고 나머지는 위 영역별 시험이다). 영역별 구현 단계에서는 담당자가 자기 영역과 겹치는 절만 잘라 돌렸다.

**실행하지 않은 선행 실험 ([roadmap](roadmap.md) §2):** E1~E9 전부 미실행이다. 특히 E2(DXCC 해시 엔진 모델링이 가능한가)가 안 돼서 `CLAUDE.md` §11 의 예외 (a) 단계는 **실현 가능성이 시험되지 않았다.**

## 11. 미결

작성 시점(2026-10-05 19:14 KST)의 저장소를 기준으로 한 목록이었고, **통합 단계(같은 날, 영역별 구현이 끝난 뒤)에서 다시 확인해** 닫힌 것은 "닫힘"으로 표시했다. 항목마다 **확인 방법**을 적었으니 다시 확인하면 된다. 닫힌 항목은 지우지 않는다.

### 11-A. `workflows/pipeline.js` 배선

`pipeline.js` 는 **별도 영역이 병행해서 고쳤다.** **정본(`CLAUDE.md`)이 규칙으로 서술하는 동작 중 이 목록에 달려 있는 것**은 아래 항목이다. 이 표의 마지막 열은 작성 시점의 `grep` 결과였고, 통합 단계에서 `tests/parts/pipeline_family.sh`(합성 에이전트로 파이프라인 전체를 돌리고, 파이프라인이 내보내는 셸 명령을 실제 스크립트에 실행하는 시험) 가 생겨 **연결 코드가 있는지뿐 아니라 그 명령이 실제 스크립트에서 도는지**까지 확인했다. 그래도 **실제 워크플로 런타임과 실제 LLM, QEMU 로 돌린 적은 없다** ([§11-E](#11-e-확인하지-못한-것)).

| # | 요구 | 원천 | 작성 시점 `pipeline.js` |
|---|---|---|---|
| A1 | Build 시작에서 `qemu_tree.sh reset` (종료코드 2 는 `BLOCKED_ENV`), 직접 고친 `meson.build` · `Kconfig` · 머신 `.c` 는 `qemu_tree.sh record`, 재개 때 `env.json` 의 `built_at` 이 더 새로우면 재빌드 | init | `reset`·`record` 토큰 있음. 재빌드 조건(`built_at`)은 확인하지 못함 |
| A2 | 계열 코어 패치 세트: `patch_qemu_core.py --family <계열>` (MediaTek 은 `mediatek`) | machine | 토큰 있음 |
| A3 | `family_kit.py` 를 한 번 읽고 모든 위임 프롬프트에 `Family knowledge:` · `Runbook:` 줄. 오류·`note`·`missing` 은 경고와 `journal.sh decision` | guide | 토큰 있음 (`familyContext()` 를 여러 위임 지점에서 부름. **지점 전수는 확인하지 못함**) |
| A4 | 표면 칸을 선택으로 (`none` 을 정적 도출 단계에서 `BLOCKED_NO_INPUT_PATH` 로 올리지 않음), 입력 대기 관측 기반 정지 | guide, 정본 | 토큰 있음 (`autoboot`, 입력 대기 회차 수·폴링 수 인자) |
| A5 | `reached_goals` 는 관측한 칸만, 칸 상태 3종, `verify_ok` 가 검증 우회에 걸리면 `reached_bypassed` | 정본 | 토큰 있음 (`passed_over` 포함) |
| A6 | 검증 단계: `verify_prep.py` 선행, `verify.py` 에 `--round` · `--trace` · `--kernel` · `--negative-console` · `--shape-budget` · `--surface` · `--input-token` · `--verify-ok-token` · `--memdump-log` · `--stage-map`, `VERIFIER_SCHEMA` 에 `verify_bypass`, 로그 줄과 verifier 프롬프트에 건수 | verify, observe | 토큰 있음 |
| A7 | 음성 시험 회차: `make_negative_image.py` 로 `fw/lu0_negative.img` 를 만들고 한 회차 더 돌려 콘솔을 `07_logs/avb_negative.txt` 에 둔다 (실제 회차 번호와 겹치지 않게, 원본 매체는 덮지 않는다) | verify | 토큰 있음 (회차 번호 기준 9000 대) |
| A8 | `record.py` 회차 필드에 `fp_klast` · `fp_kuniq` (`kernel_uniq` 가 null 이 아닐 때만), 관측 스키마에 `channels` · `kernel_alive_evidence` · `guest_reset_signal` 등, 게스트 리셋 신호는 `guest_reset_after_jump` 후보로 분류기에, 덤프 유실 보고 | observe | 토큰 있음 |
| A9 | 덤프 영역 도출: 회차 후 콘솔에 pstore 링 이름이 있고 `memdump_plan.json` 이 없으면 `memdump_observe.py derive`, 근거는 `STATIC.md` | observe | 토큰 있음 |
| A10 | 스테이지 지도 프롬프트: `state` 는 `exec` · `encrypted` · `unconfirmed`, 종료코드 3 만 `arch_supported=false`, `confidence` 의 `derived` · `cross_checked` 는 둘 다 확정, `BLOCKED_ARCH` 문구, `unconfirmed` 는 재도출 에스컬레이션, 이미지별 실행과 순서대로 병합·번호 재부여 | stagemap | 토큰 있음 (병합·재번호는 확인하지 못함) |
| A11 | 매체: `detect_medium.py` 결과를 `STATIC.md` 와 `lu_manifest.json` 의 `medium` 에 적고 `build_lu.py --medium` 에 전달. 첫 회차 후 로그로 다시 판정해 달라지면 build 계층 재생성 | medium | 토큰 있음 (재판정 경로는 확인하지 못함) |
| A12 | 하드웨어 해시 분기: 서명 검증 프롬프트의 "무패치 통과" 문구를 `agents/fixer-secureboot.md` 와 같은 분기로 (엔진 모델링 → 라벨 달린 우회 → 정지) | canon | 분기 문구 있음 |
| A13 | 모든 fixer 위임 프롬프트에 장부 규칙(부작용 비움 금지, `#<id>`, `메타` 한 줄, `/* bypass:<id> */`)을 한 문장으로 | verify, guide | **닫힘 (통합 단계).** 여섯 fixer 에이전트 파일(`fixer-memory` · `-el3` · `-bootflow` · `-storage` · `-kernel` · `-general`)의 규칙 3 이 `fixer-secureboot.md` 와 같은 문장을 갖는다. `check_change.sh` 가 막는 것은 그대로다 |
| A14 | `patch_kernel.py` 호출 인자 4개 (§6 의 2) | 설계 | **닫힘 (통합 단계).** 세 번째 인자는 `kernel_patch_sites.json` 이고 파일이 없으면 호출하지 않는다. `fixer-kernel.md` · `kernel_gates.md` · `faults_unified.md` 가 말하던 "`patch_kernel.py` 의 PATCHES 표"는 코드에 없는 것이라 이 파일 이름으로 고쳤다 |
| A15 | 칸 상태·검증 우회 건수를 `RESUME.md` · 재현 키트 문서 생성 지시에 반영 | 정본 | **해당 없음 / 닫힘.** `RESUME.md` 는 정지 때 쓰이고 그때는 검증 전이라 우회 건수가 없다(칸 상태는 결과의 `rung_states` 에 있다). 재현 키트 README 지시는 건수와 `F2 (verify_ok 우회 N건)` 문구를 요구한다 |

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
| C9 | 매체가 eMMC 일 때 쓸 컨트롤러 골격이 없다 (`storage_hci.c.tmpl` 은 UFS 전용). 에이전트가 지식표만 보고 MSDC 모델을 쓴다 | machine | **열림.** 파이프라인의 Build 프롬프트는 매체 종류에 따라 UFS 템플릿을 쓰지 않도록 말한다. 골격은 만들지 않았다 (값을 모르는 채 구조만 쓰면 추측이 되고, 실제 MSDC 로 시험할 수단이 없다) |
| C10 | 게이트 2 의 줄 형태 비교가 전체 참조 집합(수 GB)에서 시간 예산(120초) 안에 끝나는지 측정하지 않았다 | verify | **열림.** 실제 이미지로 측정 필요 |
| C11 | ~~`verify_gates.py` 에 보안 상태 토큰이 하드코딩~~ | verify | **닫힘 (통합 단계).** 스크립트에서 모두 뺐다. 토큰은 static-analyzer 가 도출하는 `status_tokens.txt` 와 `--status-token` 에서만 오고, 파일이 없으면 보고가 "도출된 토큰이 없어 찾지 않았다"고 말한다. 그 대가로 **자동 보고가 이전보다 약해졌다** (설계 `verification.md` §7 은 도출 없이도 이 문자열을 자동으로 싣는다고 적었다) — 벤더 문자열을 코드에 넣지 않는 규칙이 우선한다 |

### 11-D. 결정이나 확인이 필요한 것

| # | 항목 | 현재 |
|---|---|---|
| D1 | ~~`examples/a136u-mt6833/` 가 `.gitignore` 에 걸려 추적·배포되지 않는다~~ | **닫힘 (통합 단계).** `!examples/a136u-mt6833` 예외를 넣었다. 커밋은 하지 않았다 |
| D2 | [roadmap](roadmap.md) §4 의 Q1 · Q2 · Q3 · Q5 · Q7 · Q10 · Q11 · Q13 은 **권고대로 적용했으나 사용자가 명시적으로 답한 기록이 없다.** Q4(게이트 2 상한) · Q8 · Q9 · Q12 는 열려 있다 | 사용자 확인 대기 |
| D3 | 엄격 모드(검증 우회 필요 시 정지): 선택 경로(`start` 인자 등)와 정지 코드 이름이 없다. 정본에는 "설계에만 있다"고 적었다 | 열림 |
| D4 | `docs/agent-architecture-rationale.md` · `docs/improvement-proposals.md` 를 갱신해 추적할지 (§8-1) | 열림 |
| D5 | 키트 `08_docs/` 자료의 입수 (roadmap Q8) | 열림 |
| D6 | 정본 §11 하드웨어 해시 예외의 선행 조건(`STATIC.md` 에 static-analyzer 가 쓰는 `hash_engine` · `hardware` 행)을 **기계가 확인하지 않는다.** 지금은 `fixer-secureboot` 프롬프트로만 집행된다. (a) 의 실현 불가 판정은 기계가 못 하고 verifier 가 읽는다 | 열림. 구현 위치는 `scripts/verify_gates.py` 의 장부 검사(`check_change.sh` 가 부른다): 이번 회차에 새로 쓰거나 고친 표지 `F` 항목이 있는데 그 행이 없으면 반려. Q3 이 답을 받기 전까지 예외는 정본에서 **잠정**이다 |

### 11-E. 확인하지 못한 것

- **QEMU 에서 실행한 것이 없다.** 모니터 클라이언트(`memdump_observe.py`)는 가짜 HMP 서버로만 시험했고, 혼합 아키텍처 머신 템플릿은 컴파일만 했고, `cpu.c` 패치가 TCG 의 AArch32 CPU 생성을 실제로 열어 주는지는 바이너리를 만들어 보지 못했다 (작업한 macOS 의 SDK 로는 QEMU 10.2.2 의 `hw/display/apple-gfx.m` 을 빌드하지 못해 전체 링크를 하지 못했다).
- 실제 Linux·WSL 에서 `setup_env.sh` 로 QEMU 를 내려받아 빌드하는 전 과정, GNU tar 에서의 `qemu_tree.sh`, Windows 브리지의 인자 변환은 확인하지 못했다.
- arm32 도출은 **한 기기의 이미지 둘(LK, 프리로더)** 로만 확인했다. 임계값(복사 끝 허용 오차 192 B, 리터럴 풀 적중 8 이상, 대조 비율 3배)은 그 이미지와 합성 입력으로 맞춘 값이다. 프리로더의 두 번째 앵커는 `jump_literal` 경로 하나로 약하다. 헤더 레이아웃은 참조 이미지에서 읽은 것이지 규격과 대조한 것이 아니다.
- 프리로더의 진입 PC: GFH 가 선언한 PC(`0x201000`)의 워드가 0(ARM 의 `andeq`, 사실상 nop)이라 구현은 앞의 0 워드를 건너뛰어 설계값 `0x201004` 에 맞춘다. 실제 BROM 이 선언 PC 로 점프하고 그 인출을 관측한다면 한 워드 차이가 난다.
- 메모리 덤프 채널: 커널 줄의 `[pid:comm]` 접두 형식은 **한 커널**의 로그로만 확인했다 (`KERNEL_TASK_REGEX` 로 바꿀 수 있다). 링이 한 바퀴 돌 때 잘리는 한 줄은 복구하지 못한다. 샘플링 기본값(바닥 2초, 천장 12초, 안전계수 0.5)은 실측하지 않았다. 게스트 리셋 판정은 합성 호스트 줄로만 시험했고 설계의 가설(점프 직후 리셋)은 그대로 미검증이다.
- 게이트 1 의 한계: 호출을 가로지르는 문자열 조립(`uart_puts("# "); uart_puts("OK")`), 문자 하나씩 출력, 런타임에 풀리는 문자열, 계산된 pstore 주소, 소스 밖에서 정의된 매크로는 따라가지 못한다 (verifier 가 읽는다).
- `init` 의 pip 최소 버전(`capstone` 5.0.0 등)은 개발 환경의 한 버전에서만 확인한 하한이다. `meson` 하한은 QEMU 10.2.2 의 `meson.build` 요구와 대조하지 못했다.
- 이 작업이 만든 문서의 시험(`canon.sh`)은 문서 사이의 정합성과 문구 존재만 본다. 서술이 **옳은지**는 시험이 보장하지 않는다.
