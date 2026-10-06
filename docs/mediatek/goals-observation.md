# 목표 단계와 관측 (MT)

MT 기기에서 F1~F3 를 어떻게 정의하고, 그 칸을 어떤 채널과 토큰으로 관측하고 판정하는가.
흐름은 **사다리 칸 → 관측 토큰 → 채널 → 지문·정체 판정**이다. 현행 정의(`CLAUDE.md` §3, `pipeline.js:144-151`)가 MT 와 충돌하는 곳을 고친다.

---

# 1부. 목표 단계

## 1. 충돌하는 곳

| # | 현행 | MT 에서 | 근거 |
|---|---|---|---|
| 1 | 표면 칸이 F1 에 **필수**이고, 표면이 `none` 이면 목표가 F2/F3 여도 `BLOCKED_NO_INPUT_PATH` 로 정지 | LK 는 UART 로 로그만 내고 입력 표면이 없다. 입력 없이 커널까지 간다 (`lk boot mode = 0` → `jump to K64`) | `pipeline.js:145, :736-740` |
| 2 | `kernel_alive` = 커널 배너(`Linux version`)가 **UART 콘솔에** 찍힘 | 커널은 UART 에 아무것도 내지 않는다. 배너는 pstore 덤프에서만 보이고, 링이 돌면 사라진다 (§6, §8) | 재현 실행 |
| 3 | `verify_ok` = `milestone_tokens.txt` 의 문자열 한 줄이 콘솔에 나타남 | 검증을 우회한 상태에서도 `SECURE : Signature verification succeed (boot)` 가 찍힌다. 검증이 실제로 계산됐는지 아무 코드도 보지 않는다 | `run_full.sh:322-353`, 키트 `docs/06` |
| 4 | 용어 | 키트 README 의 "F2 `kernel_entry` (커널이 사용자 공간 `init` 실행)"은 플러그인 정의로는 **F3 칸**(`userspace`, `partitions_up`)이다 | 키트 README, `pipeline.js:144-151` |

## 2. 설계 결정

| # | 결정 | 정본 영향 |
|---|---|---|
| D1 | **표면 칸은 선택 칸이다.** 도출값이 `none` 이면 사다리에서 빼고 `autoboot` 로 기록한다. `BLOCKED_NO_INPUT_PATH` 는 정적 도출 단계에서 서지 않고, **회차가 입력을 기다리며 멈춘 것이 관측되었을 때**만 선다 | §3 (표면), §10 (정지 코드) |
| D2 | **칸의 상태를 셋으로 나눈다:** `reached` / `reached_bypassed` / `not_reached`. `verify_ok` 는 검증 우회 장부([bypass-policy](bypass-policy.md))에 해당 항목이 하나라도 있으면 `reached_bypassed` 다 | §3, §7 규칙 5, §11 |
| D3 | **등급 보고는 칸 상태를 그대로 쓴다.** `verify_ok` 가 `reached_bypassed` 이면 "F2 도달"이라고 쓰지 않고 "F2 (verify_ok 우회 N건)" 으로 쓴다. 등급을 낮추는 것이 아니라 도달 서술을 정직하게 바꾼다 | §3 |
| D4 | **`kernel_alive` 는 "커널만 낼 수 있는 줄이 어느 관측 채널에서든 확인됨"으로 일반화한다.** 우선순위: ① `Linux version` 배너 ② 대체 토큰(`Booting Linux`, `Kernel command line`, `Freeing unused kernel memory`, `Kernel_init_done` 등) 중 커널 시각과 태스크 접두(`swapper`, `init`, `kworker`)가 붙은 줄. 대체 토큰으로 판정하면 기록에 "배너 미관측"을 남긴다 | §3 |
| D5 | **F3 이후(Android 서비스 기동, `sys.boot_completed`)는 정의하지 않는다.** GPU·TEE 모델링이 필요한 별도 문제이며 키트 문서도 같은 결론이다 | 없음 |
| D6 | 보고서·문서의 등급 용어는 플러그인 정의로 통일한다. 키트의 "F2 = 사용자 공간 init" 표기는 쓰지 않는다 | 없음 |

D1 의 이유: 정적으로 "입력 경로 없음"을 도출해 정지하면 MT 는 한 번도 실행되지 못한다. 입력이 필요한지는 실행을 해 봐야 안다. 단 입력을 기다리며 멈춘 것이 관측되었는데 입력 경로가 없다면 기존처럼 정지한다.
**결정이 필요한 것:** D1 은 [roadmap](roadmap.md) Q1, D3 은 Q2.

## 3. MT 사다리와 재현 실행의 관측 문자열

재현 실행(2026-10-05)의 원문이다. 채널은 §7 의 정의를 따른다.

| 칸 | 관측 (원문) | 채널 | 비고 |
|---|---|---|---|
| `stage_entry`: preloader | UART 첫 출력 (시작 후 0.4초) | uart | |
| `stage_entry`: BL31 | **UART 증거 없음.** 호스트 줄 `warm reset to AArch64 requested … RVBAR=0x48c03000` 은 머신이 낸 진단이라 증거가 될 수 없다 (규칙 7) | 트레이스 PC | 진입 PC `0x48c03000` 의 실행으로 확인 ([verification](verification.md) 항목 4) |
| `stage_entry`: LK | `[BLDR] jump to 0x48200000`, `[LK] segment = 0x2` (3.6초) | uart | |
| `medium_up` | `[SD0] Initialized, eMMC45` | uart | |
| `partitions` | `[GPT_LK]Success to find valid GPT.` | uart | |
| `verify_ok` | `SECURE : Signature verification succeed (boot)` | uart | **우회 장부와 대조 필수.** 이 줄은 `avb_safe_memcmp` 스텁 위의 성공이다 |
| `kernel_entry` | `[LK]jump to K64 0x40080000` (19.4초) | uart | |
| `kernel_alive` | `Linux version 4.14.186-27210951 …` (커널 시각 0.000000) | memdump | 두 번째 스냅샷에서만 관측 (§8-2). 대체: `Freeing unused kernel memory: 5632K` (97초대) |
| `userspace` (F3) | `init: init first stage started!` | memdump | |
| `partitions_up` (F3) | `mmcblk0: p1 p2 … p50` | memdump | 패턴을 `\bsda: sda\d` 에서 `mmcblk\d+: p\d+` 도 인정하도록 |
| `super_mounted` (F3) | `[libfs_mgr]Created logical partition system on device /dev/block/dm-0` | memdump | |

## 4. 판정 흐름 (변경점)

1. static-analyzer 가 `surface` 를 `shell | fastboot | none` 으로 도출한다 (기존).
2. `none` 이면 사다리에서 표면 칸을 빼고 `autoboot: pending` 으로 둔다. 정지하지 않는다.
3. 회차가 `kernel_entry` 에 도달하면 `autoboot: observed` 로 확정한다. 도달 못 하고 입력 대기 신호(콘솔이 프롬프트에서 멈춤 등)가 관측되면 그때 `BLOCKED_NO_INPUT_PATH`.
4. 칸 판정 시 해당 칸이 우회 장부의 검증 우회(표지 F)에 걸리면 `reached_bypassed`.
5. `reached_goals` 는 **관측한 칸만** 담는다. 현행은 `goals.slice(0, goalIndex)` 라서 관측하지 않은 낮은 칸을 도달로 보고한다 (`pipeline.js:1892-1893`, 규칙 5 와 긴장).

---

# 2부. 관측

## 5. 흐름

토큰은 static-analyzer 가 펌웨어에서 도출하고(§9), 채널로 수집하고(§7, §8), 지문으로 정체를 판정한다(§10).

## 6. 문제

| # | 사실 | 근거 |
|---|---|---|
| 1 | UART 는 프리로더와 LK 까지만 출력한다. `[LK]jump to K64` 이후 게스트 UART 줄은 **0줄**이다 | 재현 실행 `console.txt` (점프 이후 호스트 info 줄 4개뿐) |
| 2 | 커널 로그는 pstore(ramoops) 메모리를 QEMU 모니터 `pmemsave` 로 약 12.6초마다 덤프해 병합한 것뿐이다 | 키트 `run.sh`, 재현 실행 61 스냅샷 |
| 3 | 커널 커맨드라인은 `console=tty0 console=ttyS0,921600n1` 인데도 UART 가 침묵한다. **원인은 미확인**이다 (§12-2) | 재현 실행 |
| 4 | 현행 `run_full.sh` 는 UART 한 파일만 읽고(`grep -qF "$token" "$OUT"`), 지문(콘솔 고유 줄 수, 예외 수)도 UART 와 트레이스 기준이다. 커널이 전진하는 동안 UART 지문이 고정되어 **정체로 읽힐 수 있다** | `run_full.sh:196-205, :313`, `stop_conditions.py:66-89` |
| 5 | pstore 링은 약 15초 분량이라 초기 로그가 덮인다. 키트 증거 5개 전부에서 `Linux version` 이 0회였다 | 키트 `kernel_run*.log` |

## 7. 채널

| 채널 | 내용 | 게스트 증거인가 | 수집 |
|---|---|---|---|
| `uart` | 게스트 UART TX | **예** | QEMU stdout (현행) |
| `memdump` | pstore 를 메모리 덤프로 복원한 커널·init 로그 | **예** (호스트가 RAM 을 읽은 것이고 머신이 쓰지 않아야 한다) | 모니터 `pmemsave` (신설) |
| `host` | 머신의 `info_report` 등 진단 (`qemu-system-aarch64: info: …`) | **아니오** (우리가 낸 것) | stderr |
| `trace` | `-d int,in_asm` 필터 결과 | 진입 PC 확인용 | 현행 `trace_filter.py` |
| `disk` | 실행 후 userdata 를 읽은 산출물 | 진단용 | `REHOST_EMMC_WRITEBACK` (사본 이미지) |

**게스트 콘솔 = `uart` + `memdump`.** `host` 는 포함하지 않는다. 호스트 줄이 섞이면 우회 설명 문자열이 머신 소스 리터럴과 일치해 게이트 1 이 **65건을 거짓 적발**한다 (재현 실행에서 실측, [verification](verification.md) §3).

## 8. 메모리 덤프 채널

### 8-1. 위치와 크기: 도출한다

| 방법 | 근거 |
|---|---|
| LK 로그의 예약 메모리 표 `mblock_reserve-R … 0x48090000 size 0xe0000 name:pstore` | 재현 실행 [R] |
| 커널 커맨드라인의 `ramoops.mem_address=0x48090000 ramoops.mem_size=0xe0000 ramoops.console_size=0x40000 ramoops.pmsg_size=0x10000` (LK 가 직접 넣는다) | 재현 실행 [R]. 이전에 "도출 근거 미확인"이던 것이 이것이다 |
| DTB `reserved-memory` 의 ramoops 노드 | 미확인 |

키트 `run.sh` 는 `0x48090000`, `917504` 를 **하드코딩**했다. 플러그인은 위 두 출처에서 도출하고, 도출 근거를 `STATIC.md` 에 적는다.

### 8-2. 덤프 시점

재현 실행 스냅샷의 실측 (**이 사실의 정본**이다. 다른 문서는 이 절을 가리킨다):

| 스냅샷 | 점프 후 | 담긴 커널 시각 | 줄 | 배너 |
|---|---|---|---|---|
| 1 | +3.5초 | (없음) | 0 | 없음 (pstore 콘솔이 아직 등록되지 않음) |
| 2 | +16.1초 | 0.0 ~ 13.3 | 1,452 | **있음** |
| 3 | +28.7초 | 0.0 ~ 26.1 | 3,173 | 없음 (링이 한 바퀴 돌아 덮임) |
| 4, 5 | +41.3, +54.0초 | 0.0 ~ 38.8, 51.6 | 3,236, 3,307 | 없음 |

- pstore 콘솔은 커널 시각 약 10.8초에 등록되고 그때까지의 로그를 **재생**한 것으로 추정된다 (B 조사, 미검증). 첫 스냅샷이 비어 있고 두 번째에서 0.0초부터 보이는 것과 맞는다.
- 링 용량은 `console_size` 0x40000(256 KiB)이고 이 구간에서 약 3,200줄이다. **링이 한 바퀴 돌기 전에 덤프가 한 번이라도 찍혀야** 초기 로그(배너)가 남는다. 이번 실행은 두 번째 스냅샷이 그 조건을 만족했다.
- 이전 키트 실행에서 로그가 9.4초부터 시작한 것은 같은 원인으로 설명된다 (첫 내용 있는 덤프가 링이 돈 뒤에 찍힘). 즉 **배너 관측은 호스트 속도에 달린 우연**이다.

설계:

| 규칙 | 내용 |
|---|---|
| 간격 | **링 용량 ÷ 최근 로그 생성 속도의 절반 이하**로 적응한다. 고정 12.6초는 초기에는 충분하지만, 후반에 `read_all_tc_temperature` 가 로그의 66%(85,277줄 중 56,712줄)를 채우는 구간에서는 부족할 수 있다 |
| 시작 | `kernel_entry`(UART `jump to K64`) 관측 직후부터 덤프하되 **첫 5~10초는 비어 있을 수 있음**을 전제로 한다 |
| 병합 | 스냅샷 간 합집합으로 `(커널 시각, 텍스트)` 를 중복 제거·정렬한다 (키트 `pmerge.py`) |
| 유실 검출 | 연속한 줄의 시각 간격이 1.5초를 넘으면 유실 의심으로 세고 **합계를 보고한다.** 재현 실행은 4구간, 합 8.3초 / 768초 |
| 소유권 | 머신 소스는 이 영역에 쓰지 않아야 한다. 정적 검사로 확인한다 ([verification](verification.md)) |
| 링 용량 | `console_size` 를 늘리려면 커맨드라인 변경이 필요하다. 이는 우회 정책의 대상이다 ([bypass-policy](bypass-policy.md)) |

### 8-3. 변환 허용 규칙

관측을 가공할 때 위조에 쓰이지 않게 **삭제·치환만 허용하고 추가는 금지**한다. 원본은 항상 함께 보존한다.

| 규칙 | 키트의 사용 |
|---|---|
| R1: 주소 `0x…` 리터럴을 `0x` 로 치환 | 59,994회 |
| R2: kallsyms 로 해석된 줄(`calling fn+0x…`, `initcall … returned`, `BOOTPROF:…`) 삭제 | 31,618줄 |
| R3: pstore 경계 표시(`DBGC`) 삭제 | 36줄 |
| R4: `: [0x…] = ` 헥스 줄 삭제 (`pmerge.py`) | |

텍스트 모드로 읽으면 앞의 `\r` 이 붙은 게스트 줄이 조용히 버려진다 (키트 verifier 가 발견). **바이너리로 읽는다.**

## 9. 마일스톤 토큰

`milestone_tokens.txt` 의 형식(`<milestone>\t<token>`)에 **채널 열**을 추가한다.

| milestone | token | channel |
|---|---|---|
| `kernel_entry` | `jump to K64` | `uart` |
| `kernel_alive` | `Linux version` | `memdump` |
| `kernel_alive` (대체) | `Freeing unused kernel memory`, `Kernel_init_done` | `memdump` |
| `partitions_up` | `mmcblk\d+: p\d+` | `memdump` |

- 토큰은 static-analyzer 가 **펌웨어 바이너리에서 도출**한다 (벤더 문자열을 코드에 넣지 않는다, `CLAUDE.md` §3). 키트의 토큰은 수작업으로 고른 것이라 도출 기록이 없다.
- `kernel_alive` 는 **커널 시각과 태스크 접두**(`swapper`, `init`, `kworker`)가 붙은 줄만 인정한다.
- 정규식 하나로만 판정하지 않는다. 키트의 `kernel_alive()` 는 타임스탬프가 붙은 줄이 하나라도 있으면 참이다 (규칙 6 의 "문자열 정규식 단독"에 해당). 판정은 토큰 + 커널 시각 연속성 + 머신 소스가 pstore 영역에 쓰지 않는다는 정적 확인을 함께 쓴다.

## 10. 지문과 정체 판정

| 항목 | 변경 |
|---|---|
| 지문 | UART 지표(콘솔 고유 줄 수, 예외 수 자릿수)에 **커널 채널 지표**를 추가: 마지막 커널 시각, 커널 고유 줄 수, 도달한 init 서비스 상태 |
| 정체 | 채널별로 계산한다. 커널이 전진하면 UART 가 고정이어도 정체가 아니다 |
| `timeout_bound` | "더 오래 실행하니 콘솔이 더 나왔다"의 기준을 커널 채널에도 적용한다 |

## 11. 시간 예산

재현 실행(트레이스 없이)의 벽시계이고 키트 기록과 함께 적는다 (**이 사실의 정본**이다).

| 마일스톤 | 재현 실행 | 키트 기록 |
|---|---|---|
| LK 점프 | 19.4초 | 15.5초 |
| `mmcblk0` 파티션 열거 | 60.7초 | 47.7초 |
| `Kernel_init_done` / first stage init | 123.9초 | 110.3초 |
| `Switching root` | 136.5초 | 122.8초 |
| second stage init | 199.7초 | 160.3초 |
| `zygote` 시작 | 414.5초 | 297.9초 |

- **F2 (`kernel_alive`)**: 두 번째 스냅샷이 찍히는 시작 후 약 35초면 판정된다. 현행 기본 `TIMEOUT=200` 으로 충분하다.
- **F3 (`userspace`, `partitions_up`, `super_mounted`)**: 시작 후 약 140초면 모두 관측된다. 단 **`-d int,in_asm` 트레이스를 켠 상태의 벽시계는 측정하지 않았다 (미확인).**
- 키트의 초기 7회차는 한 회차 3시간(합 36.65시간)까지 예외 루프로 돌았다. 예외 수가 10⁶ 을 넘으면 조기 종료하는 규칙이 필요하다 ([status](status.md) 3-3 ②).
- 실행 환경에 따라 벽시계가 약 1.4배 달라진다. 시간 한도는 절대 초가 아니라 **마일스톤 기반**으로 둔다.

## 12. 초기 정지와 UART 침묵

### 12-1. 초기 정지 (12회 중 3회, 키트 측정)

키트는 "점프 후 커널이 아무 로그도 남기지 않고 멈춘다, 원인 미확정"이라고 적었다. 호스트 줄을 비교한 **가설**이 있다 (검증하지 않았다).

| 실행 | 점프 | 호스트 줄 `UNMODELLED read 0x10007514` | 의미 |
|---|---|---|---|
| run1 | +15.5초 | +566.4초 | `bootchecker` 재부팅 직전 |
| run5 | +15.5초 | +481.3초 | `bootchecker` 재부팅 직전 |
| 재현 실행 | +19.4초 | 없음 | 재부팅 없음 |
| **run4 (초기 정지)** | +15.8초 | **점프 후 +0.38초** | 이후 줄 없음, 커널 로그 0바이트 |

정상 실행에서 이 읽기는 **게스트가 재부팅을 시작하는 순간에만** 나타난다. 초기 정지에서는 점프 0.38초 뒤에 나타나므로 "침묵한 정지"가 아니라 **점프 직후 게스트 리셋**일 가능성이 있다. pstore 콘솔이 커널 시각 10.8초에야 등록되므로 그 전의 패닉은 로그가 남지 않고, 머신에 리셋 모델이 없어 CPU 가 멈춘다. `0x10007514` 블록의 정체(TOPRGU 추정)는 **미확인**이다.

설계 함의:

| # | 내용 |
|---|---|
| 1 | 리셋/워치독 블록 접근을 **정지점 신호**로 승격한다 (분류 이름 후보: `guest_reset_after_jump`) |
| 2 | 커널 시각 10.8초 이전의 정지는 pstore 로 볼 수 없으므로 게스트 리셋 감지가 유일한 관측이다 |
| 3 | 키트 `run.sh` 는 85초 후에야 정지를 판정한다. 리셋 신호로 훨씬 일찍 판정할 수 있다 |
| 4 | 원인이 미확정인 재시도는 **횟수와 함께 보고서에 남긴다.** 숨기지 않는다. 키트의 자동 재시도는 최대 3회다 |

### 12-2. UART 침묵 (이 사실의 정본)

| 확인된 사실 | 증거 |
|---|---|
| 커맨드라인이 `console=ttyS0,921600n1`, `mtk_printk_ctrl.disable_uart=0` 을 요청한다 | 재현 실행 [R] |
| 커널 로그에 `console [pstore-1] enabled`(커널 시각 10.835초)는 있고 **`console [ttyS0] enabled` 줄은 없다.** `ttyS0` 가 등장하는 줄은 커맨드라인뿐이다. 다만 `mtk-8250-dma: DMA address bits: 34`, `Missing dma-requests property, using 127.`(12.71초)가 있으므로 8250 DMA 드라이버의 probe 는 시작된다 | `kernel.log:47, :470, :1095-1096` |
| UART 모델은 TX(`+0x0`)와 LSR(`+0x14`=`0x60`)만 구현하고 소스 주석이 "UNVERIFIED 16550-ish" 이다 | `machine_preloader.c:183-256` |

**원인은 미확인이다.** 후보(커널 DT 에서 uart 노드 비활성, MTK UART 드라이버가 모델에 없는 레지스터를 사용, 콘솔 등록 실패)는 어느 것도 검증되지 않았다. 앞서 `console=ram` 사례로 설명한 것은 이 펌웨어에는 맞지 않는다. 확정적인 것은 **"MT 에서는 UART 없이 `kernel_alive` 를 판정할 별도 채널이 필수"**라는 점뿐이다.

## 13. 구현 후크 (현행 코드)

| 위치 | 용도 |
|---|---|
| `run_full.sh:196-205` | QEMU 인자에 모니터 소켓 추가 |
| `run_full.sh:326-329`, `:313` | 토큰 형식에 채널 열, 판정을 단일 파일에서 채널별로 |
| `uart_harness.py:166-185` | stderr 를 곁채널로 파싱하는 선례 (`REHOST-RX`) |
| `fingerprint_lib.sh`, `stop_conditions.py` | 커널 채널 지표 추가 |

## 14. 구현에서 정해진 것 (0.28.0)

설계와 다르게 정했거나 설계에 없던 것이다. 파일은 [status](status.md) §10 의 P5 에 있다.

| 항목 | 구현 |
|---|---|
| 계획 파일 | `memdump_plan.json` 은 영역의 위치(`region_base`)와 크기(`region_size`)가 도출된 때만 쓴다. **`console_size`(링 용량)는 선택이다:** 어느 출처도 주지 않으면 0 이고 스캔은 영역 전체를 링으로 가정한다 (덤프 간격이 길어져 링이 한 바퀴 돌 수 있으므로 `STATIC.md` 에 미확정이라고 적는다). 파이프라인이 회차 뒤에 콘솔에서 자동으로 도출하는 경로는 이와 달리 `console_size` 도 찾았을 때만 계획을 쓴다 (링 용량을 추측하지 않으려는 결정. 분석가가 쓰는 계획과 어긋나는 점은 [status](status.md) §11-D D7). 선택 키 **`reset_patterns`**(호스트 줄 정규식 목록)와 **`reset_window_s`** 를 더 읽는다 (리셋 신호용). 파일이 없으면 채널은 꺼지고 회차는 이전과 같다 |
| 도출 | `memdump_observe.py derive` 가 부트로더 로그의 pstore·ramoops 줄과 커맨드라인 `ramoops.*` 토큰에서 영역을 정한다. **서로 어긋나면 만들지 않는다.** DTB `reserved-memory` 노드에서의 도출은 구현하지 않았다 (계획의 `source` 에 `dtb` 를 받을 수는 있다) |
| 간격 | `0.5 ×` 링 용량 ÷ 최근 최대 로그 생성 속도, 바닥 2초 · 천장 12초(조절 가능). `kernel_entry` 토큰이 콘솔에 나온 뒤 시작하고 시한 직전에 마지막 덤프를 찍는다. 원본 스냅샷은 워크스페이스가 아니라 `$TRACE_DIR/memdump_N` 에 둔다 (`TRACE_KEEP` 로 정리) |
| 병합 | 삭제만 한다 (헥스 줄, 덤프 끝에 잘린 줄). **링이 한 바퀴 돌 때 잘리는 한 줄은 복구하지 못하고** 유실 검출(1.5초 초과 간격)에도 잡히지 않는다 |
| `kernel_alive` | `uart` 토큰은 문자열 일치(이전과 같음). `memdump` 토큰은 **커널 시각과 태스크 접두(`[pid:comm]`)가 붙은 줄이 있고 로그에 그런 줄이 둘 이상**이어야 인정한다. 접두 형식은 한 커널의 로그로만 확인했고, 다른 형식이면 작업 폴더의 `kernel_task_regex.txt`(첫 비어 있지 않은 줄이 정규식 하나, 첫 캡처 그룹이 태스크 이름)로 바꾼다. 환경변수 `KERNEL_TASK_REGEX` 는 명시적 덮어쓰기로 남고 둘이 있으면 환경변수가 이긴다. 정규식은 줄 텍스트(타임스탬프 뒤)의 처음 64자에서 **검색**하며(고정하지 않는다), 올바르지 않으면 알리고 기본 형식으로 판정한다. 스캔 보고의 `task_regex` 가 어느 형식이 판정했는지 말한다. 대체 토큰으로만 맞으면 증거에 "배너 미관측" |
| `kernel_alive_evidence` | 객체 또는 null (`channel` · `token` · `kernel_time` · `task` · `line` · `banner` · `via` · `note`). UART 만이면 `{channel: "uart", note}` |
| 게스트 리셋 신호 | **내장 패턴이 없다.** 계획의 `reset_patterns` 나 `REHOST_RESET_PATTERNS` 에 든 정규식이 타임스탬프가 붙은 호스트 줄에 맞고, 그것이 하니스가 기록한 `kernel_entry` 시각으로부터 창 안일 때만 선다 |
| 지문·정체 | 커널 채널이 켜져 있을 때만 `fingerprint.json` 에 `channels` · `kernel` · `guest_reset` 이 들어간다 (채널이 꺼져 있고 호스트 줄이 있던 회차는 `channels.host_lines` 만 싣는다). `kernel_log` · `host_log` 는 항상 싣는다 (없으면 null). 정체는 **마지막 커널 시각 또는 고유 줄 수가 이전 최고치보다 약 10% 이상 늘 때** 풀리고, 최고치 근처의 흔들림은 풀지 않는다. `timeout_bound` 프로브도 커널 채널의 고유 줄 수를 본다 |
| 조기 종료 | `MAX_EXCEPTIONS`(기본 0 = 꺼짐)가 켜지면 `trace_filter.py` 가 정지 파일을 세우고 하니스가 따른다. 그 회차는 마지막 스냅샷이 없다 |
| 호스트 줄 | 회차가 `qemu-system-*:` 줄을 냈으면 **계획이나 `REHOST_RESET_PATTERNS` 와 무관하게** `07_logs/host_N.txt` 로 나뉘고 `console_N.txt` 는 게스트 줄만 남는다. 채널(계획 또는 리셋 패턴)이 켜져 있으면 줄이 없어도 빈 파일이 남고(켜져 있고 조용했다는 뜻), 꺼져 있고 줄도 없으면 파일을 만들지 않는다. `observation.json` 의 `host_log` · `kernel_log` 가 경로이고 파일이 없으면 null 이다 |
| 쓰기 보호 영역 | 계획을 쓸 수 있으면 `run_full.sh` 가 `REHOST_MEMDUMP_REGION=<base>:<size>`(16진, `0x` 접두)를 QEMU 프로세스의 환경에 내보낸다. 머신이 호스트가 읽는 영역에 쓰지 않게 하는 보호다. 계획이 없거나 쓸 수 없으면 **설정하지 않고** 호출자 환경의 옛 값도 지운다. 값은 `memdump_observe.py region <계획>` 이 만들고 64비트를 넘는 범위는 거부한다. 계획의 키 이름은 설계 시점의 `base` · `size` 가 아니라 `region_base` · `region_size` 다 |
| 미확인 | 실제 QEMU 모니터와의 대화(배너·프롬프트·에코, `pmemsave` 지연, `-serial stdio` 와의 공존)는 가짜 HMP 서버로만 시험했다. 설계 §12-1 의 가설은 그대로 미검증이다 |
