# 머신과 주소 지도 (MT)

혼합 아키텍처 체인을 실행하는 머신의 골격, QEMU 코어 패치, 핸드오프, 주소 창 도출, 정지점 지식을 정리한다.
패치 정책은 [bypass-policy](bypass-policy.md), 부팅 매체 합성은 [boot-medium](boot-medium.md) 에 있다.

> **분담:** 플러그인은 **구조 골격, 진행 가이드, 지식표, 참조 예제**를 준다. 칩별 주변장치 모델, 폴링 비트, 패치 장부는 **에이전트가 대상 펌웨어에서 도출한 값으로** 쓴다 ([README](README.md) §1 원칙 2).

## 1. 키트 머신의 구조

`machine/machine_preloader.c` (2,072줄, 머신 `rehost-sma136ua136usqsfdyj1-preloader`).

| 구성 | 내용 | 근거 |
|---|---|---|
| CPU | **AArch64 cortex-a55 를 먼저**(QEMU CPU 인덱스 0), 프리로더용 AArch32 CPU 를 그다음에 | `:1842-1872`, 우회 #97 |
| 인터럽트 | `arm-gicv3` (2 CPU, 288 IRQ), 아키텍처 타이머 13 MHz | |
| 프리로더 적재 | QEMU 가 `-kernel preloader.img` 로 컨테이너를 넘기고 머신이 `place_container()` 로 적재 | `:1694` |
| 핸드오프 | 프리로더가 `RVBAR`(`0x0c53c900`)에 진입값을 쓰고 `RMR` AA64\|RR + WFI → 머신이 WFI 스핀(`0x226270`)을 2 ms 가상시간 폴링으로 감지해 AArch64 CPU 를 reset 하고 R0..R14 를 X0..X14 로 복사 | `handoff_tick :1640`, `:1655-1667` |
| SMC | **진짜 BL31 이 처리한다.** 머신은 SMC 를 가로채지 않는다 | B 조사 [S] |
| 런타임 패치 | `lk_patches[]` 53항목 + `lkp_tick` (LK 11, 커널 42) | `:1489-`, `:1622-` |
| MMIO | 섀도우 378 + 읽기 덮어쓰기 48 + catch-all + 전용 모델 (§6) | |
| 진단 | `REHOST_LK_PATCHES`, `REHOST_TIME_SCALE`, `REHOST_LOG_KEY`, `REHOST_EMMC_IMG`, `REHOST_EMMC_WRITEBACK`, `REHOST_MSDC_TRACE*` | `run.sh`, 소스 |

## 2. 키트 문서와 코드의 불일치 (설계에 미치는 영향)

키트 문서 전반의 신뢰도 표는 [status](status.md) §9 에 있다. 여기에는 **머신 설계에 영향을 주는 것**만 둔다.

| 키트 문서의 서술 | 코드·실행 사실 | 설계에 미치는 영향 |
|---|---|---|
| 코어 패치가 "`interrupt_handler` 로 SMC 를 보드가 처리"하고 `arm_emulate_firmware_reset`, 핸드오프 QEMU 버그 4건 수정을 포함 | 패치(96줄)는 머신 등록, `cpu.c` 의 `aarch64=false` 제한 해제, `interrupt_handler` 훅이다. **머신은 이 훅을 설정하지 않고 해당 심볼도 호출하지 않는다.** 핸드오프는 `cpu_reset(g_cpu64)` + `rvbar` 속성 + 레지스터 복사로 구현된다 | **MT 템플릿에 "SMC 셔임"을 넣을 필요가 없다** (키트 `docs/08` §3-4 의 지침과 다르다). 코어 패치로 필요한 것은 `cpu.c` 제한 해제 하나다 |
| 런타임 패치는 "원본 바이트가 일치할 때만" | 2바이트 단위, **엔트리끼리 독립**이고 빌드 ID 검사가 없다. LK 영역 패치 11개는 **LK 가 실행되기 전**에 적용된다. 프리로더 코드 패치 6곳은 적재 시 불일치하면 `exit(1)` 하지만 `ret0_patches` 2건은 사전 검사가 없다 | §4 |
| 소스 헤더 주석 | `load_base 0x200f10`, `reset_pc 0x201604`, `max_cpus = 1` 등 **폐기된 v1 서술이 남아 있다** | 참조 예제로 쓸 때 제거 |

## 3. QEMU 코어 패치

| 패치 | 현행 `patch_qemu_core.py` | MT 에 필요 | 비고 |
|---|---|---|---|
| `interrupt_handler` SMC 훅 (`cpu.h`, `helper.c`, `op_helper.c`) | 있음 (3패치) | **불필요** (진짜 BL31 이 SMC 를 처리) | 키트도 훅은 있으나 쓰지 않는다 |
| `cpu.c`: `aarch64=false` 제한을 KVM 에만 적용 (TCG 는 허용) | **없음** | **필요** | 키트 run 1 이 정확히 이 제한(`'aarch64' feature cannot be disabled unless KVM is enabled`)에서 `run_ok:false` 로 죽었다 |
| 머신 등록 (`hw/arm/Kconfig`, `meson.build`) | 현행 방식 확인 안 함 | 필요 | 구현 메모: 스크래치 트리에서 `hw/arm/meson.build` 에 `files()` 를 더하는 것만으로 컴파일은 됐다 (Kconfig 항목은 쓰지 않음). **최종 링크는 확인하지 못했다** ([status](status.md) §11-E) |

→ MT 용 코어 패치 확장은 **한 건**이다. 이 한 건이 없으면 AArch32 CPU 를 만들 수 없다. 패치는 `init` 이 아니라 **Build 에서 계열별로** 적용한다 ([init-clean](init-clean.md) §5).

## 4. 런타임 패치 엔진 (설계)

| 항목 | 키트 | 설계 |
|---|---|---|
| 대상 | LK·커널 메모리(`lk_patches[]`), 프리로더 컨테이너(`code_patches`) | 둘을 구분해 기록한다 |
| 선검사 | 2바이트 원본 일치 | + **엔트리 그룹 원자성**(같은 우회의 여러 엔트리는 전부 일치할 때만 적용), + **대상 빌드 식별**(커널 `Linux version` 문자열 해시 등), 불일치 시 **적용하지 않고 기록** |
| 시점 | 2 ms 가상시간 폴링 | 적용 시점(어느 스테이지 실행 전)을 장부에 기록 |
| 주소 | VA/PA 하드코딩 (`4.14.186-27210951` 한정) | `0x40080000 + (VA − 0xffffff8008080000)` 공식 사용 조건(KASLR 없음)을 장부에 기록 |
| 장부 | 소스 표 + 주석. 우회 번호와 1:1 대응 아님 (패치 53행, 기록 92건) | [bypass-policy](bypass-policy.md) §4 |
| 도출 | 커널 BUG/Oops 의 `pc` + kallsyms | kallsyms 해독을 `verify_prep.py` 에서 분리해 도출 입력으로 쓴다 |

현행 `patch_kernel.py` 는 4바이트 워드 정적 파일 패치이고 `Image.patched` 를 게스트에 전달하는 경로가 코드에 없다. MT 의 패치는 **압축 해제 후 메모리 대상**이므로 이 스크립트를 확장하는 것이 아니라 **신설**이다. 단 이번 범위(F2 까지)에서 시험 대상은 이 한 기기의 LK+커널 패치 53항목뿐이므로, **엔진을 일반화하기 전에 장부 형식과 선검사 규칙만 먼저 확정**하고 엔진은 첫 구현(P8)에서 한 기기로 시험한다.

## 5. 템플릿 설계

현행 `templates/machine_full.c.tmpl` 은 CPU 1개, A64 레지스터(`sctlr_el[1]`, `cpacr_el1`), `has_el3`/`has_el2` 를 전제로 하고, `pipeline.js:837-845` 는 arm32 에서 "템플릿을 쓰지 말고 도출 사실로 직접 작성"을 지시한다. Exynos 도 `machine_full.c.tmpl` 은 골격이고 13개 요소는 에이전트가 도출값으로 채운다. MT 에서도 같다.

| 누가 | 무엇을 |
|---|---|
| **플러그인** | 구조 골격(아래 표), 진행 가이드 ([runbook](runbook.md)), 지식표 (§7, §8), **참조 예제** `examples/a136u-mt6833/` (키트 소스. 값 차용 금지로 표시. 현행 `examples/s921n-exynos2400` 도 같은 위치의 참고 자료이며 폐기된 트랙 1 의 산출물이라는 경고가 달려 있다) |
| **에이전트** | 도출한 값으로 칩별 주변장치 모델, 폴링 비트, 패치 장부를 쓴다 |

| 항목 | 내용 |
|---|---|
| 이름 | `machine_mixed_arch.c.tmpl` (AArch32 와 AArch64 가 섞인 체인용) |
| 골격 | CPU 생성 순서, GIC, 핸드오프 감시, 타이머, 메모리·예약 영역, MMIO 층(§6), 전용 모델 훅, 매체 모델 연결, 런타임 패치 엔진, UART **단일 출력 경로**, 진단 환경변수 |
| 칩 상수 | 템플릿에 두지 않는다. `STATIC.md` 에서 **도출한 값만** 쓴다 (규칙 3) |
| `.interfaces` | 필수 (QEMU 10.2.2 에서 없으면 `-M help` 가 타입을 못 찾는다). 현행 템플릿 결함은 [status](status.md) §2. 구현 메모: `machine_full.c.tmpl` 은 `arm_aarch64_machine_interfaces`, `machine_mixed_arch.c.tmpl` 은 키트가 이 머신 종류에서 쓴 `aarch64_machine_interfaces` 를 쓴다. 두 배열의 차이는 `-M help` 로 비교하지 않았다 |
| 핸드오프 전후 | `g_post_handoff` 를 1급 개념으로 둔다 |
| 파이프라인 | `BLOCKED_ARCH` 의 의미 변경은 [family](family.md) §6 |

CPU 생성 순서 규칙 (일반화): BL31 은 MPIDR Aff0=0 에 해당하는 GIC redistributor 프레임 0 만 초기화한다. QEMU 는 GIC 의 CPU 번호를 **생성 순서**로 정하므로, BL31 이 실행되는 AArch64 CPU 를 먼저 만들지 않으면 커널 tick 이 없다. 키트가 이것을 gdb 로 GIC 레지스터를 읽어 규명하는 데 약 20시간을 썼다 (자동 도출 난이도: 어려움).

## 6. 주소 지도

펌웨어가 접근하는 주소 창을 어떻게 도출하고 기록하는가. 키트가 쓴 방식을 일반화하되, 키트가 **잃어버린 정보**를 복구하는 것이 핵심이다.

### 6-1. 키트가 쓴 메커니즘

| # | 메커니즘 | 규모 (재현 실행) |
|---|---|---|
| ① | DTB 블록 **RW 섀도우**: 전용 모델과 겹치는 9개를 뺀 378개를 "마지막에 쓴 값을 읽어 주는" 메모리로 매핑 | 387항목, 합계 12,181,423 B |
| ② | **읽기 덮어쓰기 표**: 폴링 루프가 기다리는 비트를 읽는 시점에 주입. 각 행에 "폴링 루프 주소 + 비트 + 이유" 주석 | 48행 (`read_overrides` 6 + `read_and_masks` 2 + `read_or_masks` 40) |
| ③ | **catch-all**: `0x0c000000`~`0x1fffffff` 우선순위 −10. 읽기 0, 쓰기 무시, 4 KiB 페이지별 **최초 접근을 `UNMODELLED` 로 로그** (`:1170-1193`) | 20페이지 보고 |
| ④ | **폴링 진단**: 같은 주소를 3,000번 연속 읽으면 `POLL 0x… = 0x…` 로그 | 3건 (`0x10228100/120/10c`) |
| ⑤ | **전용 모델**: UART, MSDC0+eMMC(+RPMB), APXGPT, PMIF/PWRAP(+PMIC 레지스터 파일), DXCC, GPIO 스텁, 버스프로텍트, SPM, cp15 구현정의 저장소 등 | 약 9개 |
| ⑥ | QEMU 표준 모델 | `arm-gicv3`, 아키텍처 타이머 |

핸드오프 전후에 같은 레지스터의 의미가 바뀌는 곳은 `g_post_handoff` 플래그로 나눈다 (SPM `PWR_STATUS`, PMIC `HWCID`, 타이머 배속, MSDC DMA).

### 6-2. 키트의 구멍

| # | 구멍 | 근거 |
|---|---|---|
| 1 | **섀도우 창은 첫 접근을 기록하지 않는다.** `shadow_read`/`shadow_write` 에는 로그가 없고 반복 읽기만 `poll_note` 가 센다. 378개 창을 일괄로 열면 **펌웨어가 실제로 건드린 창이 무엇인지가 사라진다.** 우리 템플릿이 일괄 매핑을 경계해 온 이유(`machine_full.c.tmpl:296-297`)와 같다 | `machine_preloader.c:1108-1166` |
| 2 | 섀도우 읽기 콜백 안에 SPM, DRAMC 같은 **칩별 특례가 직접 섞여 있다**. 일반 메커니즘과 칩 상수를 분리할 수 없다 | `:1108-1135` |
| 3 | `dtb_blocks[]` 387항목을 **만든 스크립트와 원본 DTB(`fdt_entry0.dts`)가 키트에 없다.** 표가 소스에 하드코딩이다. DTB 에 없는 eFuse(`0x11c10000`)는 수동 추가분 | B 조사 |
| 4 | **어느 DTB 를 썼는지 기록이 없다.** 부트로더 단계에는 쓸 DTB 가 없을 수 있다 (`pipeline.js:751-755` 는 DTB 를 F2 이상 자산으로 취급) | 키트, 코드 |
| 5 | 폴링 비트 DB 가 소스 표와 주석뿐이라 분류기와 fixer 가 읽을 수 없다. 우회 번호와도 연결되지 않는다 | |

### 6-3. 원칙과 기록 위치

DTB 일괄 개설과 관찰 기반 모델링은 **함께 쓴다.** 단 일괄로 연 창도 **첫 접근을 기록해서** "무엇이 실제인지"를 잃지 않는다.

| 층 | 역할 | 변경점 |
|---|---|---|
| 섀도우 | DTB(또는 코드 리터럴)에서 얻은 창을 RW 섀도우로 연다 | **첫 접근을 4 KiB 페이지 단위로 `ACCESSED` 로그** (catch-all 의 `UNMODELLED` 와 같은 형식). 칩별 특례는 콜백 밖 **표**로 뺀다 |
| 읽기 덮어쓰기 | 폴링 루프가 기다리는 완료 비트를 읽기 시점에 주입 | 소스 표와 `STATIC.md` 의 "주소 창" 표를 **같은 행**으로 연결한다 |
| catch-all | DTB 에 없는 창을 잡는다 | 그대로. `UNMODELLED` 는 도출 입력 |
| 폴링 진단 | 무한 폴링을 정지점 신호로 | 그대로. 임계(3,000)를 템플릿 상수로 문서화 |
| 전용 모델 | 상태를 가진 것 (UART, 타이머, PMIC 통신, 매체, 버스프로텍트 SET/CLR/STA) | 모델 종류(M)와 도출 근거를 기록 |

**기록 위치는 별도 JSON 이 아니라 `STATIC.md` 의 "주소 창" 표다.** 새 산출물을 만들지 않는 이유:

- 펌웨어당 기록은 `STATIC.md` 하나이고, **응답에만 있는 사실은 아무에게도 전달되지 않는다** (`CLAUDE.md` §6). 이 정보를 읽는 것은 스크립트가 아니라 분류기와 fixer 다.
- 기계 판독이 필요한 소비자(스크립트)가 생기면 그때 같은 열로 JSON 을 파생한다.

표의 열: `base`, `size`, `name`, `source`(`dtb` \| `disasm` \| `observed` \| `assumed`), `model`(`shadow` \| `override` \| `dedicated` \| `catchall`), `phase`(`pre_handoff` \| `post_handoff` \| `both`), `kind`(`M` \| `V` \| `S`), `evidence`(디스어셈블 함수 주소, 로그 줄, DTB 노드), `bypass`(우회 번호), `security_effect`(§6-5). 값은 프로필이 아니라 여기에만 둔다 (펌웨어별 워크스페이스 산출물). **구현(2차):** `verify.py` 가 혼합 아키텍처 머신(소스에 `handoff_tick`)에서 이 표가 있는지, 열 열 개가 다 있는지, `security_effect` 가 빈 행이 몇 개인지를 `address_windows` 로 **보고만 한다** (참고 8, 판정과 게이트 수는 바뀌지 않는다, [verification](verification.md) §11). 표를 쓰게 하는 것은 Build 프롬프트가 템플릿 맨 위 Conventions 블록을 가리키는 것이다 (열을 프롬프트에 되풀이하지 않는다).

### 6-4. 도출 절차

| 단계 | 입력 | 자동화 |
|---|---|---|
| 1 | DTB `reg` 블록 목록 (어느 DTB 인지 기록) | 쉬움 |
| 2 | 부트로더 로그의 **예약 메모리 표** (`mblock_reserve-R …`, §6-6) | 쉬움 (UART 에서 관찰) |
| 3 | 첫 실행 → `ACCESSED`/`UNMODELLED`/`POLL` 로그 수집 | 쉬움 |
| 4 | 폴링 루프를 디스어셈블해 완료 비트 도출 (`UNMODELLED`/`POLL` 주소 주변) | 중 (`semi`: 후보는 자동, 대체 값은 판단) |
| 5 | 상태기계가 필요한 창(PMIF, PWRAP, MSDC, GPT 타이머)을 펌웨어 폴링 코드에서 도출 | 어려움 (`manual` 이 많다. MSDC 가 가장 크다) |

병목은 5단계다 ([bypass-policy](bypass-policy.md) §6).

### 6-5. 보안 경로에 영향을 주는 값

값(V)이라도 펌웨어의 **서명 검증 경로를 바꾸면** 보안 우회와 같이 취급한다. 사례(eFuse 값 0 → `[LIB] NS-CHIP`, `[SBC] sbc_en = 0`, DXCC 수명주기 5 보고, 잠금 상태)와 정책은 [bypass-policy](bypass-policy.md) §3 에, 탐지는 [verification](verification.md) §7 에 있다. 이 절의 규칙은 하나다: 펌웨어가 읽는 퓨즈·수명주기·잠금 값은 "주소 창" 표에 `security_effect: true` 로 기록한다. 퓨즈 값 0 이 실제 기기의 값이라는 근거는 **없다** (도출 불가).

### 6-6. 예약 메모리 맵 (관찰)

LK 가 출력하는 `mblock_reserve-R` 표에서 도출한 값이다 (재현 실행). 이 표를 읽으면 pstore, 커널, DTB 위치를 **정적으로 얻을 수 있다.**

| 주소 | 크기 | 이름 | 용도 |
|---|---|---|---|
| `0x40080000` | `0x7c00000` | `kernel_addr_mb` | 커널 |
| `0x47c80000` | `0x80000` | `dtb_kernel_addr_mb` | DTB |
| `0x48080000` | `0x10000` | `ram_console` | |
| `0x48090000` | `0xe0000` | `pstore` | **커널 로그 덤프 대상** ([goals-observation](goals-observation.md) §8) |
| `0x48200000` | `0x900000` | LK | |
| `0x48c00000` | `0x200000` | `atf-reserved` | BL31 |
| `0x48f00000`, `0x49000000` | | `pl-drambuf`, `pl-boottag` | 프리로더가 쓰는 인수 |
| `0x76a00000` | `0x4000000` | `tee-reserved` | TEEGRIS |
| 그 밖 | | SSPM, MCUPM, SPM, SCP, DPM, ccci … | **예약만 하고 코프로세서는 구동하지 않는다** |

### 6-7. 근거 없이 정한 값 (기록 필수)

| 값 | 키트의 처리 | 비고 |
|---|---|---|
| 프리로더 "SRAM" 크기 | 8 MiB 평면 RAM | 실제 크기 미도출 |
| `0x0` 벡터 페이지 | `b .` 8개 + SWI 슬롯 `bx lr` | BROM 이 남기는 상태가 아니다 |
| eMMC CID 의 나머지 7바이트 | 소스에 임의 숫자 | 게스트에 `ro.boot.serialno` 로 보인다 |
| GPIO 부트스트랩 | `+0x6f0 = 0x20000` | "eMMC 분기를 고르는 값"이지 실측이 아니다 |
| SPM 비트↔도메인 대응 | MD1(bit0)만 확인, 나머지 추정 | |
| UART 레지스터 배치 | "UNVERIFIED 16550-ish" | 프리로더 드라이버로 재확인한 기록 없음 |
| DRAM 크기 | 소스 주석의 DTB `/memory`(약 1 GiB)와 모델(4 GiB 평면)이 다름 | LK 의 `mblock[i]` 는 2 GiB × 2랭크 |

이 값들은 `source: assumed` 로 표기하고 `bypasses.md` 의 "이유" 항에 근거 부재를 적는다.

### 6-8. MT 공통과 기기 전용 (키트 `docs/09` §5 기준)

| 구분 | MT 공통으로 재사용 가능 (후보) | 이 기기 전용 |
|---|---|---|
| 구조 | 2-CPU(AArch64 먼저), 런타임 패치 엔진, MSDC DMA 의미, pstore 관측 | — |
| 값 | MTK 헤더 `0x58881688`, 페이로드 오프셋 `0x200`, crt0 리터럴 풀 점프 패턴 | 로드베이스, BL31 진입, SMC 번호, `0xc001` 대기 주소, PMIC/DRAMC/SPM 오프셋, 커널 패치 VA |
| 절차 | 두 앵커 교차 확인, **증상보다 DMA 모델을 먼저 의심**, 이미지 수정 후 산출물을 원본과 `cmp` | — |

**미검증:** 다른 MT SoC(다른 PMIC, UFS 기기)에서 이 구조가 통하는지는 확인하지 않았다.

## 7. 신규 정지점 후보 (`knowledge/faults_mediatek.md`)

| 지문 (관측) | 원인 | 담당 | 비고 |
|---|---|---|---|
| `sec_check_download: 7` / 다운로드 모드 | `boot_para` 위치, oem digest 비교, 쓰기 상태 미정리 | `fixer-bootflow` | 이름 `download_mode_entry` 는 이미 등록됨 |
| 커널 tick 없음, idle 영구 | GIC redistributor 프레임 불일치 (CPU 생성 순서) | **담당 fixer 없음** (build 계층, 이름 `gic_redistributor_order`) | supervisor 가 머신 재생성으로 라우팅. 정본 관례(build 계층 행은 fixer 를 두지 않는다)와 `registry.yaml` 의 `build_layer` 에 맞췄다 |
| `kernel BUG at sspm_ipi_timeout_cb` | 코프로세서(SSPM) 펌웨어 없음 | `fixer-kernel` | **패치 전에 AP tar 에 코프로세서 이미지가 있는지 확인** (키트는 있는데 "없다"고 오판) |
| `Attempted to kill init` + `partition(s) not found` | mmc 파티션 열거 실패 | `fixer-storage` | |
| `mmcblk0 … 0 B`, `not write group aligned`, `PIO Data Timeout` | §8 | `fixer-storage` | `handles` 에 `msdc_dma_rerun`, `msdc_basic_len`, `msdc_write_lost`, `emmc_36bit_addr`, `emmc_wp_group` 추가 |
| 무작위 Oops (해제된 메모리를 덮음) | DMA 중복 실행 | `fixer-storage` | 증상 패치 금지 |
| `Software Watchdog Timer expired` | softdog (사용자 공간 ping 주체 없음) | `fixer-kernel` | |
| 점프 직후 리셋 (`0x10007514` 접근 후 정지) | **가설**, 원인 미확정 | 미정 (이름 `guest_reset_after_jump`, `registry.yaml` 에 등록하지 않음) | [goals-observation](goals-observation.md) §12-1 |

F3 이후(second-stage init, TEE 서비스)의 정지점은 이번 범위 밖이다 ([goals-observation](goals-observation.md) D5).

**구현 주의:** 새 fixer 를 추가하면 `pipeline.js:161-162` 의 `KNOWN_FIXERS` 와 `smoke.sh:574-580` 을 함께 고쳐야 한다 ([status](status.md) §5). 이번 후보는 기존 fixer 의 `handles` 확장만으로 처리해 이 문제를 피한다. 지식표가 분류기에 도달하는 경로는 [family](family.md) §5 에 있다.

## 8. eMMC 컨트롤러 지식표 (`faults_storage.md` 의 eMMC 절)

`storage_hci.c.tmpl` 은 UFS 전용이다. 방법론(드라이버를 계측기로 쓰고 관찰한 것만 모델링)은 이식한다.

**아래 표는 코드가 아니라 지식표의 행이다.** 에이전트는 이 서명을 보고 자신이 쓴 모델을 고친다. 골격 템플릿(`storage_emmc.c.tmpl`)은 선택 사항이고 레지스터 값은 담지 않는다. 레지스터·DMA 의미는 이 한 기기(MSDC)에서 얻은 것이므로 다른 컨트롤러에서의 일반성은 **미검증**이다.

| 증상 | 원인 (모델의 오류) | 해법 | 우회 |
|---|---|---|---|
| LK 가 `[SD0]` 초기화에 실패하거나 SD 경로로 빠짐 | eMMC 는 CMD8(0x1aa)/CMD55/ACMD41/CMD5 에 응답하면 안 됨 | 해당 명령 타임아웃 (INT bit9) | #74 |
| 커널이 `mmcblk0 … 0 B` | 커널 msdc 는 36비트 DMA 주소 (EXT_CSD 가 4 GiB 위) | `DMA_SA_H4B`(0x8c), GPD/BD 의 PTR_H4/NEXT_H4 | #110 |
| `not write group aligned` | 쓰기 그룹 크기 | CSD/EXT_CSD 쓰기 그룹 1 | #111 |
| `PIO Data Timeout: CMD<31>` | 쓰기보호 조회 | CMD30/31 을 0 으로 응답 | #112 |
| **실행마다 다른 Oops** (kernfs, inode) | `DMA_CTRL.START` 가 레지스터에 남아 읽혀 RMW 마다 DMA 재실행, 이미 해제된 버퍼를 덮음 | START 는 write-1 pulse, GPD 는 HWO=1 일 때만 | #119, #120 |
| 4 KiB 버퍼 뒤 124 KiB 오염 | basic-DMA 가 `DMA_LEN` 무시 | START 당 `DMA_LEN` 만큼만 | #120 |
| 파일 일부가 0 블록 | **쓰기 유실.** `BLK_NUM` 은 상한인데 그만큼 모일 때까지 대기 | START 마다 실제 바이트를 즉시 기록 | #130 |

**교훈 (지식표로 승격):** 해제된 메모리를 덮는 **무작위 Oops 는 먼저 DMA 모델의 중복 실행을 의심**한다. 키트는 이것을 CFQ 패치 3건(#114, #117, #118)으로 처치하다가 원인이 DMA 였음을 뒤늦게 알았고, 그 패치를 되돌려 재검증하지 않았다 ([bypass-policy](bypass-policy.md) §5).
