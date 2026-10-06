# MediaTek 계열 지원 설계

`/sboot-rehost:start` 가 MediaTek(MT) 기기를 끝까지 자동으로 진행하려면 플러그인을 어디서 어떻게 바꿔야
하는지 정리한 설계 문서 묶음이다.

- **설계를 담는다.** 설계는 v0.27.0 시점의 코드를 기준으로 썼다. 0.28.0 이 그 구현을 넣었으므로, 문서의 "현행"은 설계 시점의 사실이다. **구현 현황과 남은 것은 [status](status.md) §10 · §11 이 정본이다.**
- 정본·프롬프트·코드를 바꿔야 하는 항목의 통합 목록은 [roadmap](roadmap.md) §5 에 있다 (0.28.0 에서 반영했고 `plugin.json` 버전을 올렸다. 0.28.0 은 배포되지 않았고 이어진 정리가 올린 0.29.0 이 MediaTek 작업을 처음 담는 배포다).
- 구현이 설계와 다르게 정한 곳은 해당 문서의 끝 절("구현에서 정해진 것") 또는 해당 표 행에 적었다.
- 근거를 확인하지 못한 것은 **미확인**, 근거 없이 쓰인 값은 **근거 부족**, 검증하지 않은 추정은 **가설**로 표시한다.
- 같은 사실은 한 문서에만 정본을 두고 다른 문서는 그 절을 가리킨다.

---

## 1. 설계 원칙

| # | 원칙 | 의미 |
|---|---|---|
| 1 | **계열 판별은 `start` 에서 한다** | 펌웨어를 받은 시점에 MT 인지 Exynos 인지 판별하고, 그 계열의 자료 묶음(프로필, 진행 가이드, 지식표, 지도 도출 방식, 머신 시작점, 참조 예제)을 제공해 진행한다. `init` 은 펌웨어를 모르므로 판별하지 않는다 ([family](family.md)) |
| 2 | **플러그인은 가이드다. 수행은 에이전트가 한다** | 기기마다 맞춤 코드를 담지 않는다. 플러그인이 주는 것은 **순서**(지금 무엇을 해결했고, 다음에 무엇을, 그다음에 무엇을), **근거**(지식표, 참조 예제), **측정**(스크립트)이다. 사용자가 단계마다 프롬프트를 넣지 않아도 되게 한다 ([runbook](runbook.md)) |
| 3 | **수동 진행은 가이드로 환원한다** | 사용자가 수동으로 진행한 기록을 주면 Exynos 계열처럼 가이드·지식표·참조 예제로 만든다. 값은 담지 않고 항상 대상 펌웨어에서 도출한다 ([family](family.md) §7) |
| 4 | **`init` 은 깨끗한 최신 상태를 보장한다** | 옛 QEMU, 옛 Linux 쪽 도구, 옛 캐시가 남아 최신이 아닌 환경으로 진행하지 않게 한다 ([init-clean](init-clean.md)) |

"측정은 스크립트가, 해석과 제어는 에이전트가"(`CLAUDE.md` §4)를 그대로 따른다.

| 갈래 | 문서 | 성격 |
|---|---|---|
| **에이전트가 따르는 가이드** | [runbook](runbook.md), [family](family.md), 지식표 행 ([machine](machine.md) §7, §8) | 순서, 처방, 금지 사항 |
| **스크립트가 하는 측정과 게이트** | [stage-map](stage-map.md), [goals-observation](goals-observation.md), [boot-medium](boot-medium.md), [verification](verification.md), [machine](machine.md) (골격과 주소 지도) | 도출, 관측, 합성, 판정 |

## 2. 근거 자료

| 자료 | 위치 | 쓴 방식 |
|---|---|---|
| 수작업 키트 (저장소에 포함되지 않는다) | SM-A136U 를 수작업으로 진행한 키트 (`F2/docs`, `machine`, `scripts`, `evidence`) | 문서·소스·기록 판독 |
| 재현 실행 | 2026-10-05, 키트의 `start.sh` 1회 (Docker, amd64, Rosetta) | `console.txt`, `kernel.log` 원문 대조 |
| 현행 플러그인 | v0.27.0, `main` `1bb7d05` (2026-09-13 이후 변경 없음) | 코드 판독, 합성 입력 실험 (QEMU 실행 없음) |
| PR #3 | `hyu-sslab/sboot-rehost#3` "Update verify.py" (열림) | 변경 전후 비교 실험 |

대상 기기는 SM-A136U `A136USQSFDYJ1` (MT6833) 한 대다. **다른 MT SoC 에서의 일반성은 확인하지 않았다.** 문서에서 "MT 공통"은 "이 한 기기에서 도출한 일반 후보"를 뜻한다.

## 3. 확인된 사실 (설계의 출발점)

| # | 사실 | 정본 위치 |
|---|---|---|
| 1 | 키트의 커널은 프리로더 → BL31 → LK 를 거쳐 **실제로 실행된다.** 재현 실행에서 커널 배너 `Linux version 4.14.186-27210951` 이 관측되고 boot.img 의 gzip 커널 안에도 같은 문자열이 있다. 단 배너 관측은 보장이 아니다 | [goals-observation](goals-observation.md) §8-2 |
| 2 | 같은 바이너리와 머신 소스(SHA-256 일치)가 Docker 환경에서 첫 시도에 재현되었다 | [status](status.md) §3 |
| 3 | `verify_ok` 는 **검증을 우회한 상태**다 | [bypass-policy](bypass-policy.md) §3 |
| 4 | 커널 로그는 UART 가 아니라 pstore 메모리 덤프로만 관측되고, UART 가 침묵하는 원인은 **미확인**이다 | [goals-observation](goals-observation.md) §12-2 |
| 5 | (설계 시점) 키트가 MT 지원을 위해 고쳤다고 적은 항목은 저장소에 **하나도 반영되지 않았다.** 0.28.0 의 반영 현황은 [status](status.md) §1~§2, §10 | [status](status.md) §1~§2 |
| 6 | 현행 `verify.py` 는 게이트 1 이 문자 배열·바이트 배열을 놓치고, 참고 항목 4 는 통과할 수 없다 | [verification](verification.md) §2 |
| 7 | 계열 판별은 이미 `start` 에 있으나 이후 `arch` 한 값으로만 갈려 arm32 에서 정지한다. 지식표·가이드를 에이전트에 연결하는 경로도 없다 | [family](family.md) §2 |
| 8 | 현행 `init` 의 정리는 플러그인 캐시에 한정되고, 옛 QEMU 트리와 `build/` 는 재사용된다 | [init-clean](init-clean.md) §1 |

## 4. 문서 목록 (12개)

| 문서 | 답하는 질문 |
|---|---|
| [status](status.md) | 어떤 수정 항목이 반영되었고 무엇이 남았나. 키트 문서는 어디까지 믿을 수 있나. 기존 `docs/` 는 무엇을 갱신하나 |
| [family](family.md) | 계열을 언제 판별하고, 계열 자료가 에이전트에 어떻게 도달하나. 수동 진행을 어떻게 가이드로 만드나 |
| [runbook](runbook.md) | 에이전트가 MT 를 어떤 순서로 해결해 나가나 (사용자 프롬프트 없이) |
| [init-clean](init-clean.md) | `init` 이 옛 환경을 어떻게 정리하고 최신 상태를 보장하나 |
| [goals-observation](goals-observation.md) | MT 의 목표 단계(F1~F3)와 그 관측 채널·토큰·시간 예산은. 표면이 없고 검증을 우회한 경우는 |
| [stage-map](stage-map.md) | MT 부트 체인(AArch32 + AArch64 혼합, 매체 적재)을 `stage_map.json` 에 어떻게 도출·표현하나 |
| [machine](machine.md) | 혼합 아키텍처 머신의 골격, QEMU 코어 패치, 주소 지도, 신규 정지점 |
| [boot-medium](boot-medium.md) | eMMC 부팅 매체(GPT, PIT, `boot_para`, 위조 체인)를 어떻게 합성하나 |
| [bypass-policy](bypass-policy.md) | 우회를 어떻게 분류하고 어디까지 허용하나. 검증 우회는 |
| [verification](verification.md) | MT 에서 `verify.py` 를 어떻게 바꾸나. PR #3 은 어떻게 처리하나 |
| [roadmap](roadmap.md) | 구현 순서, 선행 실험, 사용자가 결정할 것, 정본 개정 목록 |
| README | 이 문서 (원칙, 근거, 색인) |

읽는 순서: `README` → `family` → `runbook` → `init-clean` → `goals-observation` → (`stage-map` · `machine` · `boot-medium`) → `bypass-policy` → `verification` → `status` → `roadmap`.

## 5. 용어

| 기호 | 뜻 | 출처 |
|---|---|---|
| **R** | 실제 실행 (펌웨어 코드가 그대로 실행됨) | 키트 `docs/09` |
| **M** | 모델링 (하드웨어 동작을 구현) | 〃 |
| **V** | 값 (레지스터를 고정값으로 응답) | 〃 |
| **S** | 스텁 (암호·서명·TEE 구간을 동작 없이 통과) | 〃 |
| **P** | 패치 (펌웨어 코드·데이터 바이트를 변경) | 〃 |
| **I** | 이미지 수정 (디스크 이미지 바이트를 수정) | 〃 |
| **H** | 호스트·QEMU 측 사정 | 이 설계 |
| 표지 **F / K / L / R / X** | 검증 위조·무력화 / 커널 패치 / LK 패치 / 프리로더 패치 / 근거 부족 | [bypass-policy](bypass-policy.md) §1 |
| 증거 **[R] [C] [S]** | 런타임 관찰 / 문서 서술 / 소스 직접 확인 | 이 설계 |

## 6. 하지 않은 것

설계 시점에는 코드, 정본, 기존 문서를 수정하지 않았고, PR #3 에 대한 GitHub 코멘트·리뷰·병합도 하지 않았다. 0.28.0 은 코드·정본·기존 문서를 수정했다 ([status](status.md) §8, §10). **구현에서도 하지 않은 것:**

- QEMU 실행. 플러그인이 MT 기기를 처음부터 진행한 적이 없다 ([roadmap](roadmap.md) P10)
- 전체 `tests/smoke.sh` 실행 ([status](status.md) §10)
- PR #3 에 대한 GitHub 코멘트·리뷰·병합
- 키트의 `08_docs/stage_map_arm32_patch.py` 열람 (키트 zip 에 없다. 입수가 필요하다, [roadmap](roadmap.md) §3). arm32 도출은 실제 이미지와 디스어셈블 근거로 다시 구현했다
