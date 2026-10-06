# init 정리 설계

사용자가 `init` 을 시작할 때 옛 QEMU, 옛 Linux 쪽 도구, 옛 캐시가 남아 **최신 플러그인 버전이 아닌 환경**으로 진행하는 경우가 나타난다. 이를 막고, 깨끗한 상태에서 최신 버전으로 환경을 만들도록 `init` 을 고치는 설계다.
MT 에만 해당하는 문제가 아니라 모든 계열에 적용된다. 계열 자료는 `start` 에서 고르고([family](family.md)), `init` 은 계열을 모르는 채 환경만 보장한다.

## 1. 현행이 정리하는 것과 남기는 것

| 대상 | 현행 | 근거 |
|---|---|---|
| 플러그인 캐시의 옛 버전 폴더 | **삭제** (최신 하나만 남김) | `purge_cache.sh` |
| 플러그인 트리의 `__pycache__` | **삭제** | `purge_cache.sh` |
| 세션이 옛 버전을 로드 중인 경우 | 종료코드 1 로 **정지**하고 재시작 안내 | `purge_cache.sh`, `skills/init/SKILL.md` Step 0 |
| `~/qemu-build/qemu-10.2.2` 소스·`build/` | **그대로 재사용** (`[[ ! -d ... ]]` 이면 건너뜀) | `setup_env.sh:41-60` |
| QEMU 트리의 머신 소스 복사본 (`hw/arm/*.c`) | **계속 쌓인다.** 이전 펌웨어의 머신이 남는다 | `sync_machine.sh` |
| 코어 패치 상태 | 멱등 패치가 남는다. 어느 패치 세트로 빌드했는지 기록이 없다 | `patch_qemu_core.py` |
| pip 모듈 (`capstone`, `lz4`, `keystone-engine`, `meson`) | **버전 고정 없음.** 설치돼 있으면 재사용 | `setup_env.sh` |
| `~/rehost/_traces/run_*.log` | 정리하지 않는다. **`verify.py` 가 이 폴더의 최신 트레이스를 읽는다** | `verify.py:74-78` |
| 시작 폴더의 `rehost_workspaces/` | 이미 있으면 **덮어쓰지 않는다**. 어느 플러그인 버전이 만든 것인지 표지가 없다 | `skills/init/SKILL.md` Step 1 |

즉 현행 `init` 의 정리는 **플러그인 자신의 캐시**에 한정되고, 그 플러그인이 만든 **도구 체인과 파생물**은 정리하지 않는다.

## 2. 층별 정리

| 층 | 대상 | 방식 | 안전 장치 |
|---|---|---|---|
| **L1 플러그인** | 캐시의 옛 버전 폴더, `__pycache__` | 자동 삭제 (현행 유지) | 이 플러그인 폴더만. 다른 플러그인은 건드리지 않는다 |
| **L2 도구 체인** (Linux/WSL 쪽) | `~/qemu-build/` (소스, tarball, `build/`), pip 모듈 | **환경 매니페스트 불일치 시 삭제 후 재구축.** `init --clean` 이면 무조건 | **표지가 있는 것만** 지운다 (§3). 사용자가 따로 설치한 QEMU 는 건드리지 않는다 |
| **L3 임시·파생물** | `/tmp/sboot_*` (트레이스 FIFO 등), `~/rehost/_traces/`, QEMU 트리의 머신 복사본 | 자동 삭제 | 플러그인이 만든 이름 패턴만 |
| **L4 워크스페이스** (시작 폴더) | `rehost_workspaces/<id>/` (펌웨어별 작업 기록) | **기본 보존.** 옛 버전이 만든 것이면 **보고만** 한다. 삭제는 `--wipe-workspaces` 를 명시했을 때만 | 삭제 전에 대상 목록·크기를 출력하고, 가능하면 삭제 대신 아카이브로 이동 |

L4 를 기본 보존하는 이유: 수 시간~수 일 진행한 작업 기록이 들어 있고, 한 번 지우면 되돌릴 수 없다. "완전히 깨끗한 상태"는 사용자가 **명시적으로** 요청했을 때(`--wipe-workspaces`)만 L4 까지 간다.

## 3. 환경 매니페스트

**플러그인 버전이 아니라 환경 개정 번호**로 판정한다. 플러그인 버전은 문서만 고쳐도 오르는데, 그때마다 18분짜리 QEMU 를 다시 빌드할 이유가 없다.

| 파일 | 위치 | 내용 |
|---|---|---|
| **요구** `env_manifest.json` | 플러그인 안 | `env_revision`(정수, 환경 요구가 바뀔 때만 올림), QEMU 버전(10.2.2), pip 모듈 최소 버전, 필수 도구 목록 |
| **현재** `~/.sboot/env.json` | 사용자 Linux 쪽 | `env_revision`, 실제 QEMU 버전, pip 버전, 빌드 시각, 만든 플러그인 버전, **표지**(`created_by: sboot-rehost`) |

`init` 은 **패치를 적용하지 않은 기준(pristine) 빌드**만 만든다. 코어 패치는 계열마다 다르므로 Build 단계에서 계열별로 적용한다 (§5). 그래서 패치 세트는 매니페스트의 재구축 조건에 넣지 않는다 (패치 정의가 바뀌어도 기준 빌드를 다시 만들 이유가 없다).

| 비교 결과 | 처리 |
|---|---|
| 현재 파일 없음 + `~/qemu-build` 있음 | 표지가 없으므로 **지우지 않는다.** "출처 불명의 QEMU 트리가 있습니다" 보고. 구현은 새 위치에 짓지 않고 멈춘다 (§11) |
| `env_revision` 이 요구보다 낮음 | L2 삭제 → 재구축 |
| QEMU 버전 불일치 | L2 삭제 → 재구축 |
| pip 최소 버전 미달 | 해당 모듈만 재설치 |
| 모두 일치 | 검사만 하고 끝 (현행 "두 번째 펌웨어부터는 부를 필요 없음" 유지) |

`check_env.sh` 가 같은 비교를 하고, 불일치면 `BLOCKED_ENV` 로 정지하며 "`/sboot-rehost:init` 을 부르세요"를 안내한다 (`start` 의 두 번째 게이트).

## 4. init 흐름 (정정)

| 단계 | 내용 | 현행 대비 |
|---|---|---|
| 0 | L1 정리 (옛 캐시, `__pycache__`). 세션이 옛 버전이면 **정지·재시작 안내** | 유지 |
| 1 | 버전 게이트 (`check_version.sh`) | 유지 |
| 2 | **환경 매니페스트 비교** → 불일치 층 판정 | 신설 |
| 3 | **L2 삭제 후 재구축.** 패치 없는 기준 빌드를 만들고 매니페스트를 기록 | 현행은 재사용. 패치는 Build 에서 계열별로 |
| 4 | **L3 정리** | 신설 |
| 5 | L4 보고 (옛 버전 워크스페이스 목록). `--wipe-workspaces` 이면 아카이브 후 삭제 | 신설 |
| 6 | `rehost_workspaces/_inbox` 생성 (이미 있으면 덮어쓰지 않음) | 유지 |
| 7 | 완료 보고: **지운 것의 경로와 크기, 지우지 못한 것과 이유, 남긴 것** | 확장 |

## 5. start 시점의 위생 (펌웨어 단위)

`init` 이 만든 환경이 깨끗해도 **다른 펌웨어를 한 번 돌리면** QEMU 트리가 오염된다 (머신 복사본, Kconfig·meson 항목, 계열별 코어 패치).

| 시점 | 내용 |
|---|---|
| Build 시작 (워크스페이스의 첫 빌드) | 이전 펌웨어가 QEMU 트리에 더한 파일을 **pristine 상태로 복원**하고, **이 계열의 코어 패치 세트**와 **이 펌웨어의 머신**만 적용한다. 더한 파일의 목록(`touched files`)을 기록해 복원 대상을 정한다 |
| 효과 | 계열 간 오염 방지 (MT 의 `cpu.c` 패치가 Exynos 실행에 남는 것, 이전 펌웨어의 머신이 같은 트리에 등록된 채 남는 것) |
| 비용 | 소스 복원 후 증분 빌드. 전체 재빌드는 아니다 |

## 6. 사용자 시나리오

| 상황 | 흐름 |
|---|---|
| 새 플러그인 버전이 나옴 | `/plugin marketplace update` → 재시작 → `init` (환경 개정이 같으면 검사만) |
| 옛 QEMU 로 진행하던 사용자 | `start` → `check_env.sh` 가 매니페스트 불일치 → `BLOCKED_ENV` → `init` → L2 재구축 |
| 완전히 처음부터 | `init --clean` (L1~L3 전부). 작업 기록까지 지우려면 `--wipe-workspaces` |
| 세션이 옛 버전을 로드 중 | 현행처럼 정지하고 재시작 안내 (이미 로드된 것은 캐시를 지워도 바뀌지 않는다) |

## 7. "시작 폴더"에 대한 해석 (확인 필요)

플러그인의 SessionStart 훅 `ensure_inbox.ps1` 은 `CLAUDE_PROJECT_DIR`(세션을 연 폴더) 아래에 `rehost_workspaces/_inbox` 를 만든다. 이 설계는 "Windows 시작 폴더"를 **이 폴더**로 이해했다.

| 이 설계가 정리하는 것 | 건드리지 않는 것 |
|---|---|
| 그 폴더 안의 `rehost_workspaces/` 중 플러그인이 만든 파생물 (L3, 그리고 `--wipe-workspaces` 명시 시 L4) | Windows 의 시작프로그램 폴더(`shell:startup`), 사용자의 다른 파일 |

다른 곳을 뜻한 것이면 알려 달라. (**미확인**)

## 8. 보고와 정직성

- 지운 것은 **경로와 크기**를 보고한다. 지우지 못한 것은 이유와 함께 보고한다.
- 표지가 없는 것을 지우지 않는다.
- 세션이 이미 로드한 옛 버전은 캐시를 지워도 바뀌지 않으므로 **정지하고 재시작을 요구**한다 (현행 유지). "정리했다"고 보고하면서 옛 코드로 계속 도는 것이 가장 나쁘다.
- 18분짜리 재구축이 일어난다는 사실을 시작 전에 알린다.

## 9. 영향받는 파일 (구현 시)

| 파일 | 변경 |
|---|---|
| `skills/init/SKILL.md`, `CLAUDE.md` §14 | init 흐름과 `--clean`, `--wipe-workspaces` |
| `scripts/purge_cache.sh` | L3 정리 추가 (또는 별도 스크립트) |
| `scripts/setup_env.sh` | 재사용 조건을 매니페스트 비교로, pip 버전 고정, 매니페스트 기록 |
| `scripts/check_env.sh` | 매니페스트 비교와 `BLOCKED_ENV` |
| `scripts/sync_machine.sh`, `pipeline.js` Build | pristine 복원과 `touched files` 기록 |
| `scripts/verify.py` | `find_trace` 를 워크스페이스에 묶음 ([verification](verification.md) §3) |
| (신설) `env_manifest.json` | 요구 환경 |
| 버전 | 위가 동작 표면이므로 버전 상승 필요 |

## 10. 확인하지 못한 것

- Windows 쪽 플러그인 캐시와 `installed_plugins.json` 의 구조가 모든 설치 경로에서 같은지 (macOS 와 Linux 네이티브에서의 `init` 동작)
- `~/rehost/_traces` 외에 플러그인이 만드는 임시 경로가 더 있는지 전수 조사
- 이 세션에서 만든 Docker 이미지·볼륨은 플러그인이 만든 환경이 아니므로 이 설계의 대상이 아니다. 현행 `init` 은 Docker 를 모른다 (macOS/컨테이너 지원은 별도 설계)

## 11. 구현에서 정해진 것 (0.28.0)

설계와 다르게 정했거나 설계에 없던 것이다. 파일은 [status](status.md) §10 의 P1 에 있다.

| 항목 | 구현 |
|---|---|
| 단계 순서 | §4 는 L2 재구축 뒤에 L3 · L4 를 둔다. 구현은 `clean_env.sh` 한 번으로 L2 삭제 · L3 · L4 를 **먼저** 끝내고 `setup_env.sh`(백그라운드)를 그 뒤에 돌린다. 진행 중인 빌드의 로그(`/tmp/sboot_setup.log`)를 L3 가 지우지 않게 하려는 순서다 |
| 표지 없는 트리 | 새 위치에 짓지 않는다. `pipeline.js` · `run_full.sh` · `sync_machine.sh` · `patch_qemu_core.py` 가 `~/qemu-build/qemu-10.2.2` 를 하드코딩하고 있어 새 위치로 가면 소비자가 모두 깨지기 때문이다. 기본은 `setup_env.sh` 가 종료코드 4 로 멈춘다. `init --replace-unmarked` 를 주면 그 트리를 **삭제가 아니라** `qemu-10.2.2.unmarked.<시각>` 으로 옮기고 표준 경로에 새로 만든다. 옛 `setup_env.sh` 로 설치한 기존 사용자는 업그레이드 뒤 한 번 이 안내를 본다 |
| L3 | 기본은 **마지막 수정이 1시간 이전**(`CLEAN_MIN_AGE_SEC`)인 것만 지운다 (실행 중일 수 있는 임시 파일·트레이스 보호). `--clean` 은 나이와 무관하다. QEMU 트리의 머신 복사본은 기본에서 되돌리지 않고 보고만 한다 (되돌리면 이미 빌드된 워크스페이스의 머신이 코어 패치를 잃는다). 되돌림은 Build 시작의 `qemu_tree.sh reset` 의 일이다 |
| 판정 | `env_revision` 이 요구보다 **높으면** 일치로 본다 (notes 에 기록). QEMU 버전은 정확히 같아야 한다. pip 모듈은 `capstone` 만 필수이고 `meson` · `lz4` · `keystone-engine` 은 optional 이다 (설치돼 있는데 최소 버전 미만이면 문제로 본다). `init` 이 지우는 pip 모듈은 `env.json` 의 `pip_installed`(init 이 설치하기 전에는 없던 것)뿐이다 |
| 표지 | tarball 의 표지는 트리의 `.sboot_created` 와 별개인 `<tarball>.sboot_created` 이고, `setup_env.sh` 가 직접 내려받았을 때만 만든다 (미리 놓아 둔 tarball 은 지우지 않는다) |
| `qemu_tree.sh` | `reset` 은 장부가 비어 있으면 tarball 없이도 성공(무동작)한다. 장부에 항목이 있는데 tarball 이 없으면 아무것도 바꾸지 않고 종료코드 2 다. 보조 서브커맨드 `record` 를 더했다 (원본 QEMU 파일이 아니라 Build 가 복사한 파일만 덮는 경로에서 `M`/`A` 를 가르기 위해) |
| `check_env.sh` | `QEMU` 환경변수로 바이너리를 직접 지정하면 매니페스트 비교를 건너뛰고 `env_manifest.status: skipped` 로 밝힌다. 이 예외를 유지하기로 했다 ([status](status.md) §11-B) |
| `setup_env.sh` 보강 | 끊긴 빌드를 이어 짓는다(표지 `state=building`), tarball 은 `.part` 로 받아 옮기고, 추출은 임시 폴더에 풀어 이름을 바꾼다. pip 설치 뒤 실제 버전을 다시 읽어 최소 버전을 강제하고 미달이면 종료코드 5, 빌드한 QEMU 가 요구 버전이 아니면 6 으로 멈추며 `env.json` 을 쓰지 않는다. **종료코드 7(`BLOCKED_ENV`)은 sudo 사전 점검이다:** init 은 백그라운드로 돌아 비밀번호에 답할 사람이 없으므로, apt 패키지가 실제로 필요하고(`dpkg-query` 로 가린다) root 가 아니면 설치·삭제 전에 `sudo -n true` 를 시험하고 실패하면 아무것도 건드리지 않고 멈춰 `sudo apt-get update && sudo apt-get install -y <없는 패키지만>` 줄을 낸다 (`sudo` 바이너리가 없어도 같다). 질문하지 않고, 사용자가 한 번 실행한 뒤 init 을 다시 부르면 이어진다. root 는 `sudo` 없이 `apt-get` 을 직접 부르고, 필요한 패키지가 모두 설치돼 있으면 apt 단계를 건너뛴다. `--dry-run` 도 같은 점검을 하고 계획 JSON 에 `apt {needed, checked, missing, sudo}`(`sudo` 는 `root` · `passwordless` · `unavailable` · `not_needed`)를 싣는다 |
| 보조 인터페이스 | `clean_env.sh --status` · `--layers`, `setup_env.sh --dry-run`. 판정 로직이 세 곳에 복제되지 않게 `check_env.sh` · `setup_env.sh` 가 `clean_env.sh --status` 의 판정을 가져온다 |
| 열린 것 | Build 시작의 `qemu_tree.sh reset` 호출은 파이프라인 배선이다 ([status](status.md) §11-A A1). 실제 Linux·WSL 의 18분 빌드, GNU tar 는 확인하지 못했다 ([status](status.md) §11-E) |
