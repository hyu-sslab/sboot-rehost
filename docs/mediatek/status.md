# 상태: 수정 항목 현황과 기존 문서 정리

"반영됨 / 로컬 수정 / 미반영"을 코드로 확인한 결과와, 기존 문서의 낡은 곳을 한곳에 모았다. CHANGELOG 가 아니라 현재 저장소(`main` `1bb7d05`)를 직접 읽어 판정했다. 줄 번호는 v0.27.0 기준이다.

| 상태 | 뜻 |
|---|---|
| 반영됨 | 현재 저장소에 구현되어 있다 |
| 로컬 수정 | 작업 중 어딘가에서 고쳤으나 **저장소에는 없다** |
| 미반영 | 구현되어 있지 않다 |

**요약: 저장소에 반영된 MT 수정은 0건이다.** 마지막 코드 변경(v0.27.0)은 2026-09-01이고, 이후 커밋(`1bb7d05`)은 `.gitignore` 뿐이다.

---

## 1. 키트 지침(`docs/08` §3)의 수정 항목

| 항목 | 내용 | 상태 | 비고 / 설계 문서 |
|---|---|---|---|
| 3-1 ① | `mediatek.yaml` 체인을 5단계로 (프리로더 → BL31 → TEEGRIS → LK → 커널) | 미반영 | `mediatek.yaml:20-24` 가 "TWO executable stages" → [stage-map](stage-map.md) |
| 3-1 ② | 매체 `hci_kind` 를 DTB·LK 로그로 판정 | 미반영 | `hci_kind: ufs` 고정 → [boot-medium](boot-medium.md) |
| 3-1 ③ | LK → 커널 핸드오프 사실을 프로필에 | 미반영 | 값(SMC 번호 등)은 프로필이 아니라 도출 대상 → [stage-map](stage-map.md) |
| 3-1 ④ | 표면 목표를 마일스톤 사다리로 | 미반영 | [goals-observation](goals-observation.md) |
| 3-1 ⑤ | `faults_mtk.md` 연결 | 미반영 | [machine](machine.md) §7, 전달 경로는 [family](family.md) §5 |
| 3-2 | `stage_map.py` arm32 도출 (`find_entry_stubs_arm32`, `derive_base_arm32`) | **로컬 수정** | 키트 run 19 에서 구현·검증. 저장소 히스토리 전체에 함수 없음. 패치 파일(`08_docs/stage_map_arm32_patch.py`)은 키트 zip 에 **없음** |
| 3-2 | 로드베이스를 독립된 두 앵커로 교차 확인 | 미반영 | → [stage-map](stage-map.md) |
| 3-2 | MTK 헤더·GFH 처리 | 미반영 | 프로필 텍스트뿐, 코드에 `0x58881688` 처리 없음 |
| 3-3 ① | `BLOCKED_ARCH` 를 정지가 아닌 MT 템플릿 분기로 | 미반영 | `pipeline.js:744-748`. arm32 빌드 지시(`:837-845`)는 도달 불가에 가깝다 → [family](family.md) §6 |
| 3-3 ② | 예외 수 10⁶ 초과 시 조기 종료 | 미반영 | → [goals-observation](goals-observation.md) §11 |
| 3-3 ③ | 단계별 실행 시간 한도 | 미반영 | 기본 `TIMEOUT=200` (`run_full.sh:60`) → [goals-observation](goals-observation.md) §11 |
| 3-3 ④ | 동시 실행 금지 가드 | 미확인 | 이번에 확인하지 않았다 |
| 3-4 | `machine_mtk.c.tmpl` 신설 | 미반영 | 템플릿은 arm64 전용. 키트 소스(2,072줄)가 있다 → [machine](machine.md) §5 |
| 3-5 | `storage_emmc.c.tmpl`, `fixer-storage` 의 eMMC 정지점 | 미반영 | `registry.yaml` 에 `mmc`/`msdc` 0건 → [machine](machine.md) §8 |
| 3-6 | `fixer-kernel` 런타임 패치, `fixer-secureboot` 정책, `fixer-userspace` | 미반영 | → [bypass-policy](bypass-policy.md). `fixer-userspace` 는 F3 이후라 제외 |
| 3-7 | `knowledge/faults_mtk.md` | 미반영 | 파일 없음 → [machine](machine.md) §7 |
| 3-8 ① | `verify.py` 항목 6 에 `mmcblk\d+: p\d+` 추가 | 미반영 | `verify.py:351-353` 이 `\bsda: sda\d` 뿐 → [verification](verification.md) |
| 3-8 ② | 항목 2 의 참조 이미지에 압축·파일시스템 속 구성품 포함 | 미반영 | `verify.py:484-506` 이 최상위 파일만 |
| 3-8 ③ | 표 형식 우회 기록을 4항목 형식으로 변환 | 미반영 | 변환 도구 없음 |
| 3-8 ④ | export 완료 조건("6/6 REAL")을 `verify.py` 구조에 맞춤 | 미반영 | `skills/export/SKILL.md:19, :128` |
| 3-8 ⑤ | `make_export.sh` 의 `MODE=mtk` | 미반영 | 키트는 펌웨어를 포함할 수 없다 (저작권, 9.2 GB) |

## 2. 키트 작업 중 고친 것 중 저장소에 없는 것

| 항목 | 키트 기록 | 저장소 |
|---|---|---|
| arm32 스테이지 도출 | run 19: 실제 LK(`load_base=0x48200000`)와 바이트 단위 일치, `BLOCKED_ARCH` 가 `exit 0` 으로 해소 | 없음. **패치 파일 입수 필요** |
| 머신 템플릿 `.interfaces` 누락 | 키트 PROGRESS 36행에서 발견·수정. 키트 소스에 "QEMU 10.2.2 에서 필수, 없으면 `-M help` 가 타입을 찾지 못함"이라는 주석 | `templates/machine_full.c.tmpl:333-338` 에 `.interfaces` 없음. `examples/s921n-exynos2400/machine.c:448` 에만 있음 (**MT 와 무관한 선행 결함**, [roadmap](roadmap.md) P0) |
| QEMU 코어 패치 | 키트 `patches/qemu-rehost-core.patch`(96줄)가 실제로 하는 일: 머신 등록(Kconfig, meson), **`cpu.c` 의 `aarch64=false` 제한을 KVM 에만 적용**(TCG 허용), `interrupt_handler` SMC 훅. 머신 소스는 이 훅을 설정하지 않는다 (진짜 BL31 이 SMC 를 처리) | `scripts/patch_qemu_core.py` 는 SMC 훅 3패치뿐이고 **`cpu.c` 제한 해제가 없다**. 이것이 MT 에 추가로 필요한 유일한 코어 변경이다 ([machine](machine.md) §3) |
| eMMC 매체 합성 | `mkemmc.py` (GPT + PIT + `boot_para` + 위조 체인), `patch_emmc.py` | `build_lu.py` 는 GPT 만 안다 |

## 3. 이번에 확정·해소된 사실

| 항목 | 이전 상태 | 지금 |
|---|---|---|
| `kernel_alive` 배너(`Linux version`) | 키트 증거 5개 전부 0회 (링 랩) | 재현 실행에서 커널 시각 0.000000 에 관측하나 **두 번째 스냅샷에만** 있다. 링이 한 바퀴 돌기 전에 덤프가 찍혔는지에 달린 것이라 **보장은 아니다** → [goals-observation](goals-observation.md) §8-2 |
| pstore 주소의 도출 근거 | 미확인 (키트 `run.sh` 에 상수만) | 커널 커맨드라인 `ramoops.*` 와 일치 [R] → [goals-observation](goals-observation.md) §8-1 |
| 키트가 쓴 바이너리·소스 | 동일성 미확인 | 두 키트의 SHA-256 일치 |
| 1차 검증의 UNVERIFIED 두 건 | `logging`, `DV6DAB` 문자 분할 리터럴 | 키트 소스에서 해소. 현행 `verify.py` 는 여전히 못 잡는다 |
| UART 침묵 | `console=ram` 사례로 설명했던 것 | **정정:** `console=ttyS0` 인데도 침묵한다. 원인 미확인 → [goals-observation](goals-observation.md) §12-2 |
| `surfaceflinger` | 키트: `zygote` 후 약 12초에 시작 | 재현 실행에서 미도달, 원인 미확정. F3 이후라 이번 범위 밖 ([roadmap](roadmap.md) E8) |

## 4. PR #3 (`verify.py` 정규식)

열림(`ghazard8572`, 리뷰·코멘트 없음). **그대로 병합하지 않는다.** 새 거짓 음성(문자 리터럴 `'"'`)과 지수 시간 역추적이 생긴다. 분석과 처분은 [verification](verification.md) §9 에 있다.

## 5. 개선 제안서(`docs/improvement-proposals.md`) 33개 항목

반영됨 0, 부분 반영 7, 미반영 26. 제안서의 근거 실행(Exynos 9820, 2026-08-31 ~ 09-07)이 v0.27.0 코드로 돌았고 이후 코드 변경이 없으므로 미반영이 대부분인 것이 정상이다. MT 설계에서의 처리:

| 처리 | 항목 | 이유 |
|---|---|---|
| **MT 설계에 흡수** | P-2(MMIO 접근 집계), P-3(폴링 탐지), P-4(실행 시간 관리), P-5(우회 기계 판독), P-6(커널 패치 헬퍼, Thumb 2바이트 고려), P-15(주입 감시), §8(등급 분기), 6-5(`fixer-medium`) | MT 키트가 같은 문제를 겪었다 |
| 제외 (Exynos·UFS 한정) | P-7(UFS 골격), 6-3(`fixer-hypervisor`), 6-7(MCT 타이머), 7-4 의 ITMON 지식 | MT 는 eMMC 이고 버스 모니터가 다르다 |
| 보류 | P-1(DTB 창 일괄 개설), 6-4, 6-6, 6-8, 7-3, 7-7 | 부트로더 단계에서 쓸 DTB 가 없을 수 있고(`pipeline.js:751-755`), 나머지는 MT 근거가 부족하다 |
| 별도 트랙 | 그 밖의 범용 개선 (P-8~P-14, 6-9, 6-10, 7-1, 7-2, 7-5, 7-6, 7-8, 7-9) | 이 설계의 범위 밖 |

제안서와 코드가 어긋난 곳 (설계에 영향):

- **6-5 `fixer-medium`:** 편집 대상(`build_lu.py`)이 `check_change.sh` 의 감시 범위(`06_machine/*.c|*.h`) 밖이라 게이트가 변경을 반려한다 (`check_change.sh:48, :61, :107`). 매체 변경 경로를 먼저 열어야 한다 → [boot-medium](boot-medium.md) §6
- **6-12 "새 fixer 는 파이프라인 코드를 안 고친다":** 틀렸다. `KNOWN_FIXERS` 가 `pipeline.js:161-162` 에 하드코딩되어 있고 `smoke.sh:574-580` 이 고정한다. `CLAUDE.md:132`, `docs/components.md:191` 도 같은 오류를 적고 있다.

## 6. 현행 코드의 결함 (MT 와 별개로 고칠 후보)

| # | 결함 | 근거 | 영향 | 처리 문서 |
|---|---|---|---|---|
| 1 | `run_full.sh` 의 `WATCH` 가 항상 빈 값 (`base` 는 딕셔너리인데 `isinstance(base, int)` 로 거름). 감시값(`base`)과 `verify.py` 가 찾는 값(진입 PC)도 다르다 | `run_full.sh:164-177`, `stage_map.py:408`, `verify.py:470` | 참고 항목 4 가 모든 SoC 에서 통과 불가 | [verification](verification.md) |
| 2 | `pipeline.js:878` 이 `patch_kernel.py` 를 인자 2개로 호출하는데 스크립트는 4개를 요구한다 | `patch_kernel.py:21-22` | F2 이상 Build 단계 실패 가능 (코드 판독, 실행 미확인) | [machine](machine.md) §4 |
| 3 | `avb_negative.txt` 를 만드는 코드가 없다. 읽는 곳은 `verify.py:623` 하나 | 전수 검색 | 참고 항목 5 가 모든 SoC 에서 통과 불가 | [verification](verification.md) |
| 4 | 파이프라인은 `--surface`, `--input-token` 을 넘기지만 **통합 경로 `verify_full`(`:564-650`)은 읽지 않는다** (읽는 곳은 레거시 `verify_track1` 의 `:292-311`). `--verify-ok-token` 은 파이프라인이 아예 넘기지 않는다 | `pipeline.js:1794-1796`, `verify.py:624` | 항목 5 가 기본 토큰 `"verify"` 부분문자열에 의존 | [verification](verification.md) |
| 5 | `find_trace` 가 워크스페이스·회차에 묶이지 않고 `~/rehost/_traces` 의 최신 트레이스도 읽는다 | `verify.py:74-78` | 다른 실행의 트레이스를 집을 수 있다 (키트 사례 확인) | [verification](verification.md), [init-clean](init-clean.md) |
| 6 | `HOST_DIAG` 가 `printf`·`fprintf` 를 면제하나 하니스는 QEMU stdout 전체를 콘솔 파일에 쓴다 | `verify.py:171-173`, `uart_harness.py:154-164` | 게이트 1 우회 가능 | [verification](verification.md) |
| 7 | `extract_boot_assets.sh` 폴백이 page size 를 `0x28` 에서 읽는다 (규격은 `0x24`) | `:27` | 헤더 v1 이상에서 어긋남 | [stage-map](stage-map.md) |
| 8 | `static-analyzer.md:127-134` 의 carve 기준(4 MB)이 `carve_disasm.py:96-109` 의 arch 별 기준(arm32: 512 KB)과 다르다 | 문서 대 코드 | 에이전트가 문서대로 읽으면 MT 를 carve 로 오판 | [stage-map](stage-map.md) |
| 9 | `ufs_controller` 라벨이 eMMC 기기 판정에 "UFS 컨트롤러 미완성"으로 찍힌다 | `verify.py:732-733` | 판정 문구 오류 | [verification](verification.md) |
| 10 | 표면이 `none` 이면 목표 등급과 무관하게 `BLOCKED_NO_INPUT_PATH` 로 정지한다 | `pipeline.js:736-740`, `:145` | MT(autoboot)가 정확히 걸린다 | [goals-observation](goals-observation.md) D1 |
| 11 | `qemu_abort` 경로가 `round++` 후 `continue` 하는데 루프 머리(`:934`)에서도 증가해 **번호를 하나 건너뛴다.** 또 회차 번호가 호출마다 1부터 다시 시작해 스냅샷과 로그가 덮인다 | `pipeline.js:997`, `:934`, `:917` | 기록 유실 | MT 와 무관 |
| 12 | `registry.yaml` 이 엄격한 YAML 로 파싱되지 않는다 | `:127-133` | 등록표 검사 도구를 만들 때 선결 | MT 와 무관 |

## 7. `start`·`init` 와 계열 판별

| 항목 | 현재 | 상태 | 설계 |
|---|---|---|---|
| 계열 판별 | `skills/start/SKILL.md` Step 2 가 매직으로 `soc_family` 를 정함 | **있음** | — |
| 판별 이후 계열별 자료 제공 | 판별 결과는 `profiles/` 힌트 선택에만 쓰이고 나머지는 `arch` 한 값으로만 갈림 | 미반영 | [family](family.md) §2~§3 |
| 지식표·가이드 전달 경로 | `KNOWLEDGE` 상수 고정(`pipeline.js:166-167`, `:1460`), 프로필에 포인터 필드 없음 | 미반영 | [family](family.md) §5 |
| 진행 가이드 (단계 순서) | Exynos 는 사다리·지식표·프롬프트에 분산. MT 는 없음 | 미반영 | [runbook](runbook.md) |
| MT 참조 예제 | `examples/` 에 Exynos 하나뿐이고 폐기된 트랙 1 의 산출물이라는 경고가 달려 있다 | 미반영 | [machine](machine.md) §5 |
| `init` 정리 범위 | 플러그인 캐시의 옛 버전 폴더와 `__pycache__` 만 (`purge_cache.sh`) | **부분** | [init-clean](init-clean.md) §1 |
| 옛 QEMU 재사용, 머신 복사본 누적, 옛 트레이스 오염, 환경 매니페스트, 워크스페이스 버전 표지 | 모두 없음 | 미반영 | [init-clean](init-clean.md) |

## 8. 기존 문서 정리 계획

현재 `CLAUDE.md` 와 코드를 기준으로 판정했다. **이번에는 계획만 적었고 기존 문서는 수정하지 않았다.**

- `docs/`, `README.md` 는 `check_release.sh` 의 동작 표면(`:21`) 밖이라 문서만 고칠 때는 버전 상승이 필요 없다.
- `CLAUDE.md`, `skills/`, `agents/`, `scripts/`, `plugin.json` 은 동작 표면이라 고치면 **버전을 올려야 한다.**

### 8-1. 문서별 권고

| 문서 | 추적 | 권고 | 이유 |
|---|---|---|---|
| `README.md` | O | **갱신** | 시험 수("196개")가 `CHANGELOG`(210)와 다르고, 문서 표에 세 문서가 빠져 있다 |
| `docs/components.md` | O | **갱신** | `:149-156` 이 폐기된 6항목 표인데 `:158` 은 "게이트 3항"이라 한 문서 안에서 모순이다. `patch_kernel.py` 가 실행 불가일 수 있다는 점도 반영 |
| `docs/onboarding/*` | O | **유지** (소폭 갱신) | 코드와 가장 잘 맞는다. `02` 의 정지 코드 표에 `BLOCKED_KO`·`BLOCKED_BUILD` 추가, `05` 의 버전 하드코딩(`0.27.0`) 제거. 사다리 정의가 바뀌면 `02`, `04` 를 함께 고친다 |
| `docs/bootchain-feasibility.md` | O | **유지** (역사 기록) | 머리말이 v0.18.0 시점이라고 밝힌다. 본문의 stale 참조는 의도된 것 |
| `docs/agent-architecture-rationale.md` | **X** | **갱신 후 추적** | 4.4 절 번호가 비어 있고, 끝의 표에 제목이 없고, `fixer-general` 이 언급되지 않는다 |
| `docs/improvement-proposals.md` | **X** | **갱신 후 추적** | 상태 열이 없어 "무엇이 남았나"를 알 수 없다 (72 KB 단일 문서). 상태는 §5 로 옮기고, 본문은 범용/Exynos/MT 로 분할을 검토한다 |
| `_design/REDESIGN.md`, `architecture.md`, `redesign_final.md` | X (무시됨) | **삭제 후보** | 모두 0.19.0 (통합 체인), 0.21.0 (게이트 3항) 이전 전제다. 단 `REDESIGN.md:518-540` 의 "GenericExpert 폴백은 해롭다" 기각 사유는 0.14.0 의 `fixer-general` 도입으로 뒤집혔으므로 이력을 한 줄 남긴 뒤 삭제한다 |

### 8-2. 정본·코드와 모순되는 곳

심각도가 **중간 이상**인 것만 적었다.

| 위치 | 내용 | 현재 사실 | 고칠 때 |
|---|---|---|---|
| `.claude-plugin/plugin.json:3`, `marketplace.json` | "6/6 honesty verification", "Works across … MediaTek" | 게이트는 3항이고 MediaTek 은 `BLOCKED_ARCH` 로 정지한다. 마켓에 노출되는 문구가 과장 | 버전 상승 필요 |
| `docs/components.md:149-156` | 검증 표가 폐기된 6항목 | `verify.py` 는 게이트 1~3 + 참고 4~7 | 문서만 |
| `CLAUDE.md:132`, `docs/components.md:191` | "새 fixer 는 파일 하나와 등록 몇 줄, 프롬프트는 고치지 않는다" | `KNOWN_FIXERS` 하드코딩 (§5) | 정본이라 버전 상승 필요 |
| `CLAUDE.md:450` | 디렉터리 도해에 "`verdict_script.json` 6항목 측정" | 같은 문서 §11 은 게이트 3항 + 참고 지표 | 버전 상승 필요 |
| `skills/export/SKILL.md:19, :128`, `skills/status/SKILL.md:24, :47, :61` | "6/6 REAL" 을 요구 | 현행 판정은 `VERIFIED`/`UNVERIFIED`. 문구 그대로면 export 가 막힌다 | 버전 상승 필요 |
| `scripts/make_export.sh:63-82` | 키트 `run.sh` 가 `-kernel sboot.bin` 만 넘기고 `-drive lu0.img` 를 넘기지 않음 | 통합 체인은 합성 매체가 필요하다 | 버전 상승 필요 |
| `agents/fault-classifier.md:120` | "첫 순위 fixer 만 실행" | 파이프라인은 최대 3명을 차례로 질의 (`pipeline.js:1549`) | 버전 상승 필요 |
| `docs/onboarding/01-rehosting-overview.md:19` | "미모델 주변장치는 접근 시점에 관찰한 창만 모델링" | MT 키트는 DTB 블록 섀도우 + 관찰을 **함께** 썼다 ([machine](machine.md) §6) | MT 설계 채택 시 문구 갱신 |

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
