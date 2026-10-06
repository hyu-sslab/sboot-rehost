---
name: init
description: 설치 후 1회 실행하는 환경 구축 명령. 옛 환경(플러그인 캐시, 옛 QEMU, 임시 파일)을 먼저 정리해 최신 상태를 보장하고, QEMU 10.2.2 기준 빌드와 의존성(capstone·ninja·dtc·lz4·simg2img)을 환경 매니페스트에 맞춰 설치하며, 작업 루트 rehost_workspaces/ 와 펌웨어 드롭 폴더 _inbox/ 를 만든다. 지운 것은 경로와 크기로 보고한다. --clean 은 L1~L3 를 조건 없이, --wipe-workspaces 는 작업 기록을 보관 폴더로 옮긴다. QEMU 빌드가 약 18 분 걸리므로 실행 명령과 분리돼 있다. 끝나면 사용자가 _inbox/ 에 펌웨어를 넣고 /sboot-rehost:start 를 부른다.
disable-model-invocation: true
---

당신은 **환경 구축** 오케스트레이터. 이 명령은 **한 번만** 부르면 된다.

```
/sboot-rehost:init [--clean] [--wipe-workspaces] [--replace-unmarked]
```

| 인자 | 뜻 |
|---|---|
| (없음) | **옛 것으로 입증된 것만** 정리한다. 환경이 매니페스트와 일치하면 검사만 하고 끝난다 |
| `--clean` | L1~L3 를 **조건 없이** 지우고 처음부터 다시 만든다 (표지 없는 것은 그래도 지우지 않는다) |
| `--wipe-workspaces` | L4: `rehost_workspaces/<id>` 를 **삭제하지 않고** `rehost_workspaces/_archive/<id>_<시각>` 으로 옮긴다 |
| `--replace-unmarked` | 표지 없는 QEMU 트리를 지우지 않고 **옆으로 옮긴** 뒤 새로 만든다 |

## 왜 실행 명령과 분리돼 있나

QEMU 10.2.2 빌드가 **약 18 분** 걸린다. 이걸 `start` 안에 넣으면 리호스팅을 시작한
줄 알았던 사용자가 20 분을 기다리게 되고, 그동안 무엇이 진행 중인지도 흐려진다.
환경은 한 번 만들면 펌웨어가 몇 개든 재사용되므로 분리하는 편이 맞다.

**두 번째 펌웨어부터는 부를 필요가 없다.** 매니페스트와 일치하면 검사만 하고 끝난다.

## 무엇이 "깨끗한 최신 상태"인가

옛 QEMU, 옛 도구, 옛 캐시가 남아 **최신 플러그인이 아닌 환경**으로 진행하는 일을 막는다.
판정은 플러그인 버전이 아니라 **환경 개정 번호**로 한다 — 플러그인 버전은 문서만 고쳐도
오르는데 그때마다 18 분을 들일 이유가 없다.

| 파일 | 위치 | 내용 |
|---|---|---|
| 요구 `env_manifest.json` | 플러그인 안 | `env_revision`, QEMU 버전, pip 최소 버전, 필수 도구 |
| 현재 `~/.sboot/env.json` | 사용자 Linux 쪽 | 만들 때의 `env_revision`·QEMU·pip 버전·시각·플러그인 버전, **`created_by: sboot-rehost`** |

| 층 | 대상 | 기본 | `--clean` |
|---|---|---|---|
| **L1** 플러그인 | 캐시의 옛 버전 폴더, `__pycache__` | 삭제 (최신 하나만 남김) | 같음 |
| **L2** 도구 체인 | `~/qemu-build` 의 트리·tarball, `env.json`, init 이 설치한 pip 모듈 | **매니페스트와 어긋날 때만** 삭제 후 재구축 | 무조건 삭제 |
| **L3** 임시·파생물 | `/tmp/sboot_*`, `~/rehost/_traces/run_*.log` | 마지막 수정이 1 시간 이전인 것만 | 전부 |
| **L4** 워크스페이스 | `rehost_workspaces/<id>` | **보존.** 옛 버전이 만든 것(`.sboot_version` 이 다르거나 없음)을 보고만 | `--wipe-workspaces` 일 때만 보관 이동 |

**표지가 있는 것만 지운다.** 트리는 `.sboot_created`, tarball 은 `<tarball>.sboot_created`,
`env.json` 은 `created_by`. 표지가 없으면 `skipped_no_marker` 로 보고하고 **어떤 인자로도
지우지 않는다** — 사용자가 따로 설치한 QEMU 를 init 이 지우면 안 된다.

---

## Step 0 — 옛 버전을 먼저 없앤다 (L1, 건너뛰지 않는다)

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/purge_cache.sh"
```

캐시는 버전마다 폴더가 남는다. 옛 폴더가 있으면 어떤 경로로든 옛 스킬·에이전트·
스크립트가 다시 로드될 수 있고, 그러면 회차·로그·판정이 전부 옛 규칙을 따른다.
이 저장소에서 실제로 `0.2.0` 과 `0.17.0` 이 남아 있었고 세션은 `0.17.0` 을 로드하고
있었다 — 저장소가 `0.24.0` 인데도.

이 명령은 **최신 하나만 남기고 전부 지우고**, `__pycache__` 도 지운다.

| 종료코드 | 뜻 | 할 일 |
|---|---|---|
| `0` | 최신으로 정리됨 | Step 1 로 진행 |
| **`1`** | **세션이 옛 버전을 로드 중** | **여기서 정지.** 아래 안내 후 종료 |
| `2` | 판정 불가 (개발 체크아웃 등) | 사실을 밝히고 진행 |

> **이미 로드된 것은 캐시를 지워도 바뀌지 않는다.** 세션은 시작 시점의 사본을 계속
> 쓴다. 그래서 종료코드 1 이면 **반드시 여기서 멈춘다** — 정리했다고 보고하면서
> 옛 코드로 계속 도는 것이 가장 나쁘다. 지운 것이 지금 세션이 쓰던 버전이면 재시작
> 전까지 명령이 동작하지 않을 수 있다는 점도 함께 알린다.

```
== 옛 버전을 지웠습니다 — 재시작이 필요합니다 ==
| 지운 버전 | 0.2.0, 0.17.0 |
| 남긴 버전 | 0.24.0 |
| 이 세션   | 0.17.0 을 로드 중 (지워짐) |

  /plugin marketplace update sboot-rehost-marketplace
  /plugin install sboot-rehost@sboot-rehost-marketplace
  → Claude Code 재시작 후 /sboot-rehost:init 을 다시 부르세요
```

## Step 1 — 버전 게이트

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/check_version.sh"
```

## Step 2 — 환경 비교와 사전 점검 (읽기 전용, 지우기 전에)

**멈출 일은 지우기 전에 알아낸다.** Step 3 은 L2·L3·L4 를 실제로 지우고, 그 뒤에 sudo 나
표지 없는 트리로 막히면 사용자는 트리와 `env.json` 을 잃은 채 멈춘다. 그래서 설치가 막힐지
여부를 이 단계에서 먼저 확인하고, 막히면 **Step 3 을 시작하지 않는다.** 이 단계는 아무것도
바꾸지 않는다 (Step 0 의 L1 은 이미 끝났다).

### 2a. 매니페스트 비교

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/clean_env.sh" --status
```

`status` 로 무엇이 일어날지 정해진다.

| `status` | 뜻 | 이후 |
|---|---|---|
| `ok` | 표지·`env.json` 이 요구와 일치하고 빌드 산출물이 있음 | 재구축 없음 (검사만) |
| `incomplete` | 표지는 맞고 빌드가 끝나지 않음 | 그 트리에서 **이어서** 빌드 |
| `stale` | 표지는 있으나 `env_revision`·QEMU 버전이 어긋나거나 산출물이 없음 | 삭제 후 **재구축** |
| `missing` | 트리가 없음 | **새로 구축** |
| `unmarked` | 표지 없는 트리가 있음 (사용자가 설치했거나 옛 `setup_env.sh` 가 만든 것) | **지우지 않는다.** 2c 의 안내 |

`pip_outdated` 가 있으면 그 모듈만 다시 설치된다 (QEMU 는 그대로).
`--clean` 을 받았으면 `status` 가 `ok` 여도 Step 3 이 트리를 지우므로 **재구축한다.**

**재구축이 일어나면(`ok` 가 아니거나 `--clean` 이면) 시작 전에 알린다.**

```
== QEMU 를 다시 만듭니다 ==
| 이유   | <status 의 reasons, 또는 --clean> |
| 소요   | 약 18 분 (백그라운드) |
```

### 2b. 설치 단계가 돌 것인가

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/check_env.sh"
```

| 조건 | 2c 의 사전 점검 |
|---|---|
| `--clean` 을 받았다 · `status` 가 `ok` 가 아니다 · `check_env.sh` 가 `ok: false` | **한다** (Step 4 에서 `setup_env.sh` 가 돈다) |
| 셋 다 아니다 (환경이 이미 맞다) | 건너뛴다. 설치할 것이 없으므로 sudo 도 필요 없다 |

### 2c. 사전 점검 (설치하지 않는다)

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/setup_env.sh" --dry-run [--replace-unmarked]
```

| 종료코드 | 뜻 | 할 일 |
|---|---|---|
| `0` | `action` 이 `reuse`·`resume`·`rebuild`·`fresh` | Step 3 으로 |
| **`4`** | **표지 없는 QEMU 트리** (`blocked_unmarked`) | **여기서 정지.** 아래 안내 후 종료. **Step 3 을 하지 않는다** |
| **`7`** | **apt 설치가 필요한데 `sudo` 가 비밀번호 없이 동작하지 않음** (`BLOCKED_ENV`) | **여기서 정지.** 아래 안내 후 종료. **Step 3 을 하지 않는다** |

- 이 점검은 **지우기 전 상태**를 본다. 정지 여부(종료코드 4·7)와 `apt` 만 쓴다. 계획 JSON 의
  `action` · `rebuild_minutes` 는 아직 지우기 전의 값이라 `--clean` 이면 실제 재구축과 다를
  수 있으므로, 재구축 여부와 시간은 위 2a 의 고지와 Step 3 뒤의 `l2.rebuild_needed` 로 알린다.
- 정지하면 **정리(L2·L3·L4)도 설치도 시작하지 않은 채** 끝난다. 사용자가 막힌 것을 풀고
  같은 인자로 `init` 을 다시 부르면 처음부터 같은 순서로 진행한다.
- **정지 보고의 "지운 것" 칸은 고정 문장이 아니라 실제 출력을 옮긴다.** 정지해도 Step 0 의 L1
  (옛 플러그인 캐시)은 이미 지워졌을 수 있다 — `purge_cache.sh` 출력의 `removed_detail` ·
  `pycache_detail` 이 그 경로와 크기다. Step 3 이 어떤 이유로든 이미 돈 뒤라면 그 JSON 의
  `removed` · `archived` 도 함께 싣는다. 지운 것이 없을 때만 "없음" 이라고 쓴다.

종료코드 4 는 그 트리를 이 플러그인이 만들었다는 증거가 없다는 뜻이다. 지우지 않고 보고한다.

```
== 출처 불명의 QEMU 트리가 있습니다 ==
| 위치   | ~/qemu-build/qemu-10.2.2 (표지 없음) |
| 조치   | 이 트리를 지우지 않았습니다. 정리(L2·L3·L4)와 설치도 시작하지 않았습니다 |
| 지운 것 | <Step 0 의 removed_detail 경로·크기 / 없음> |

옛 setup_env.sh 가 만든 것이 맞다면, 옆으로 옮기고(삭제 아님) 새로 만듭니다:
  /sboot-rehost:init --replace-unmarked
옮긴 트리는 ~/qemu-build/qemu-10.2.2.unmarked.<시각> 에 그대로 남습니다.
```

사용자가 `--replace-unmarked` 를 주지 않았다면 **스스로 옮기지 않는다.** 그것을 줬다면
`setup_env.sh --replace-unmarked` 로 진행한다.

종료코드 7 은 init 이 **백그라운드로 돌기 때문에** 있다. 비밀번호를 묻는 `sudo` 는 대답할
사람이 없어 18 분 동안 아무에게도 안 보인 채 멈춘다. 그래서 `setup_env.sh` 는 설치든 삭제든
시작하기 전에, 루트가 아니고 apt 패키지가 실제로 필요할 때(`dpkg-query` 로 가려낸다)
`sudo -n true` 로 먼저 시험하고, 막히면 **그 스크립트 안에서는 아무것도 설치하거나 지우지
않고** 멈춘다. init 전체로는 이 점검을 Step 3 의 삭제보다 **앞에** 두므로 L2·L3·L4 도 건드리지
않는다. `--dry-run` 이 같은 점검을 하므로 백그라운드를 띄우기 **전에** 여기서 알게 된다.
이 정지는 `AskUserQuestion` 으로 묻지 않는다 — 사용자가 터미널에서 한 번 실행하고 init 을
다시 부르면 이어진다 (이미 설치된 apt 패키지는 sudo 없이 건너뛴다).

```
== sudo 가 비밀번호를 요구합니다 — 정리도 설치도 시작하지 않았습니다 ==
| 이유   | sudo -n true 실패 (비밀번호 필요) |
| 조치   | L2·L3·L4 정리(Step 3)와 설치를 시작하지 않았습니다 |
| 지운 것 | <Step 0 의 removed_detail 경로·크기 / 없음> |

터미널에서 한 번만 실행한 뒤 /sboot-rehost:init 을 다시 부르세요:
  sudo apt-get update && sudo apt-get install -y <setup_env.sh 가 출력한 패키지 목록>
```

출력의 apt-get 줄은 `setup_env.sh` 가 **실제로 없는 패키지만** 적은 것이므로 그대로 옮긴다.
`sudo -v` 로 비밀번호를 미리 입력해 두는 방법은 `sudo` 설정(`timestamp_type`)에 따라 다른
터미널에는 통하지 않을 수 있으니 apt-get 줄을 직접 실행하는 쪽이 확실하다.

## Step 3 — 정리 (L2 · L3 · L4)

**Step 2 가 정지하지 않았을 때만 온다.** 여기서부터는 실제로 지운다.

`--clean` 이나 `--wipe-workspaces` 를 받았으면 **지우기 전에 목록과 크기를 먼저 보인다.**

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/clean_env.sh" --dry-run [--clean] [--wipe-workspaces] \
     --workspaces-root "<cwd>/rehost_workspaces"
```

그다음 실제로 실행한다 (같은 인자, `--dry-run` 만 뺀다).

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/clean_env.sh" [--clean] [--wipe-workspaces] \
     --workspaces-root "<cwd>/rehost_workspaces"
```

JSON 한 개가 나온다. 이것이 보고의 근거다 — 응답에 적은 것이 아니라 **이 출력**을 옮긴다.

| 키 | 내용 |
|---|---|
| `removed` | 지운 것 `{path, bytes, layer}` (pip 모듈은 `pip:<이름>`, bytes 는 `null`) |
| `kept` | 남긴 것과 이유 |
| `skipped_no_marker` | **표지가 없어 지우지 않은 것**과 이유 |
| `workspaces_old` | 옛 버전이 만든 워크스페이스 (보고만) |
| `archived` | `--wipe-workspaces` 로 옮긴 것 `{from, to, bytes}` |
| `failed` | 지우지 못한 것 — **숨기지 않고 보고한다** |
| `l2` | 매니페스트 비교 결과 (`status_after`, `rebuild_needed`) |

- 종료코드 `1` 이고 `needs_restart` 이면 Step 0 의 재시작 안내와 같다. 멈춘다.
- L4 는 **삭제가 아니라 이동**이다. `_inbox/` 와 `_archive/` 는 건드리지 않는다.
- **이 단계는 재구축을 시작하기 전에 끝낸다.** 백그라운드 빌드의 로그(`/tmp/sboot_setup.log`)를
  L3 정리가 지우지 않게 하려는 순서다.

## Step 4 — 재구축 (필요할 때만)

Step 3 이 끝난 뒤의 환경을 **다시** 본다 (정리로 트리가 사라졌을 수 있다).

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/check_env.sh"
```

| 결과 | 할 일 |
|---|---|
| `ok: true` | "환경 OK" 보고하고 Step 5 로 |
| 문제 있음 | 아래 순서로 `setup_env.sh` 를 실행 |

**종료코드 4·7 의 사전 점검은 Step 2c 에서 이미 했다.** 여기서 `--dry-run` 을 되풀이하지
않는다. Step 2c 가 `0` 이었다면 apt 와 sudo 는 막히지 않는다. `setup_env.sh` 는 시작할 때
같은 점검을 한 번 더 하는데 그것은 안전망일 뿐이고, 그 사이에 sudo 상태가 바뀌어 거기서
멈추면(종료코드 7, `/tmp/sboot_setup.log` 에 남는다) 그때는 Step 3 이 이미 지운 뒤이므로
**Step 3 의 `removed` · `archived` 를 그대로 보고에 싣는다.** Step 2b 가 사전 점검을 건너뛰었는데
여기서 문제가 나오면(정리가 환경을 바꿨다는 뜻이라 정상 흐름에는 없다) `setup_env.sh --dry-run`
을 지금 하고, 종료코드 4·7 이면 Step 2c 처럼 멈추되 보고에 Step 3 이 지운 것을 싣는다.

그 외에는 **18 분이 걸린다는 것을 알리고** `setup_env.sh` 를 **백그라운드**로 실행하고
**진짜 PID** 를 보고한다.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/setup_env.sh" [--replace-unmarked] > /tmp/sboot_setup.log 2>&1 &
echo "PID $!"
```

`setup_env.sh` 가 하는 것:

| 단계 | 내용 |
|---|---|
| 판정 | `clean_env.sh --status` 와 같은 판정 — `ok` 면 QEMU 를 다시 만들지 않는다 |
| 설치 | apt (없는 패키지만, 루트가 아니면 `sudo` — 비밀번호가 필요하면 **시작 전에** 종료코드 7), pip (매니페스트의 최소 버전 지정 후 **실제 버전을 다시 읽어 강제**) |
| QEMU | **패치 없는 기준(pristine) 빌드.** 코어 패치는 계열마다 달라 `start` 의 Build 가 적용한다 |
| tarball | 트리 옆에 둔다. Build 가 트리를 되돌릴 때의 원본이다 (`qemu_tree.sh reset`) |
| 기록 | 트리에 `.sboot_created`, 끝나면 `~/.sboot/env.json` |

설치되는 것:

| 도구 | 쓰임 |
|---|---|
| `qemu-system-aarch64` 10.2.2 | 머신 실행 |
| `ninja` · `meson` | 머신 재빌드 (회차마다) |
| `capstone` | 디스어셈블 — 주소·구조 도출 |
| `dtc` / `fdtdump` | DTB 파싱 (F2 이상) |
| `lz4` | BL 패키지의 `.lz4` 해제 |
| `simg2img` | AP 의 sparse 이미지를 raw 로 (F2 이상) |

셸이 Windows 면 `wsl_bridge.sh` 가 WSL 로 전환한다. 대용량 쓰기는 WSL ext4 에 둔다.

## Step 5 — 작업 폴더

```bash
mkdir -p <cwd>/rehost_workspaces/_inbox
cp "${CLAUDE_PLUGIN_ROOT}/scripts/inbox_readme.txt" \
   <cwd>/rehost_workspaces/_inbox/DROP_FIRMWARE_HERE.txt
```

- 작업 루트는 **현재 폴더(cwd) 밑**이다. 경로를 지어내지 않는다.
- **이미 있으면 덮어쓰지 않는다.** 다른 펌웨어의 작업물이 들어 있을 수 있다.
- `--wipe-workspaces` 로 워크스페이스를 옮긴 뒤에도 `_inbox/` 는 그대로 있다.
- 전부 `.gitignore` 대상이므로 플러그인 저장소 안에서 실행해도 git 에 섞이지 않는다.

## Step 6 — 완료 보고

**지운 것은 경로와 크기로, 지우지 못한 것은 이유와 함께, 남긴 것은 한 줄로** 보고한다.
Step 0 의 `removed_detail` · `pycache_detail`(L1 은 Step 0 이 이미 지웠으므로 Step 3 의 JSON 에는
다시 나오지 않는다)과 Step 3 의 JSON 을 옮기고, 응답에만 있는 사실을 만들어 넣지 않는다.

```
== 환경 준비 완료 ==
| 작업 루트 | <cwd>/rehost_workspaces/ |
| 드롭 폴더 | <cwd>/rehost_workspaces/_inbox/  ← 여기에 펌웨어를 넣으세요 |
| 환경      | env_revision <N>, QEMU 10.2.2  (OK / 백그라운드 설치 중 — PID <pid>, 약 18분) |

지운 것 (총 <크기>)
| 층 | 경로 | 크기 |
| L1 | ~/.claude/plugins/cache/.../sboot-rehost/0.17.0 | 3.1 MB |
| L2 | ~/qemu-build/qemu-10.2.2 (env_revision 0 < 1) | 1.9 GB |
| L3 | /tmp/sboot_setup.log | 12 KB |

지우지 못한 것 / 지우지 않은 것
| ~/qemu-build/qemu-10.2.2.unmarked.20261005T101500 | 표지 없음 — 이 플러그인이 만든 것으로 확인되지 않음 |

남긴 것
| 워크스페이스 2 건 (옛 버전 1 건: <id> — .sboot_version 없음) | --wipe-workspaces 로 보관 이동 가능 |

다음:
  1) 펌웨어(.zip / BL_*.tar.md5 / AP_*.tar.md5)를 _inbox/ 에 넣으세요
  2) /sboot-rehost:start          (목표 등급 기본 F2)
```

설치가 백그라운드로 도는 중이면 **그 사실을 명시**한다. `start` 는 환경이 준비되지
않았으면 `BLOCKED_ENV` 로 정지하므로, 설치가 끝난 뒤 부르면 된다.

---

## 정직성

- **폴더는 실제 cwd 밑에 만든다.** 만들었다고 보고한 경로는 실제로 존재해야 한다.
- **PID 는 진짜 PID 다.** 백그라운드로 돌렸다고만 말하고 붙이지 않으면 사용자가
  진행 여부를 확인할 수 없다.
- **옛 캐시 삭제를 보고만 하고 넘어가지 않는다.** 종료코드 1 이면 멈춘다.
- **표지가 없는 것을 지우지 않는다.** `--clean` 이어도 그렇다. 지우지 못한 것은 이유와 함께 보고한다.
- **작업 기록을 조용히 지우지 않는다.** L4 는 보고가 기본이고, `--wipe-workspaces` 도 삭제가 아니라 이동이다.
- **재구축은 시작 전에 알린다.** 18 분을 말없이 쓰지 않는다.
- **비밀번호를 기다리는 백그라운드를 만들지 않는다.** `--dry-run` 이 종료코드 7 이면 설치를
  띄우지 않고 사용자가 실행할 명령을 알려 준 뒤 끝낸다. 묻지 않는다.
- **막힐 일은 지우기 전에 확인한다.** 사전 점검(Step 2c)은 Step 3 의 삭제보다 앞선다. 정지
  보고는 그때까지 **실제로 지운 것**(Step 0 의 옛 캐시, Step 3 이 돌았다면 그 `removed` · `archived`)
  을 출력 그대로 옮기고, "아무것도 지우지 않았습니다" 라는 고정 문장을 쓰지 않는다.
- **이 명령은 워크스페이스도 `INPUT.md` 도 만들지 않는다.** 그건 펌웨어를 받은
  `start` 의 일이다. 펌웨어 없이 만들면 무엇을 대상으로 하는지 없는 껍데기가 남는다.
  (워크스페이스의 `.sboot_version` 표지도 `start` 가 쓴다 — L4 가 옛 것을 가리는 근거다.)
