# 스테이지 지도 (MT)

MT 부트 체인(AArch32 + AArch64 혼합, 컨테이너 밖 스테이지)을 `stage_map.json` 에 도출·표현하는 설계다.
메모리·주변장치는 [machine](machine.md) §6, 부팅 매체는 [boot-medium](boot-medium.md) 에서 다룬다.

## 1. 현행 한계

| # | 한계 | 근거 |
|---|---|---|
| 1 | arm32 는 도출하지 않고 종료코드 3 → `BLOCKED_ARCH` 로 정지 | `stage_map.py:365-370, :419-422, :463`, `pipeline.js:744-748` |
| 2 | 진입 스텁 시그니처가 AArch64 전용(`mrs xN, currentel` + `msr vbar_el*`). AArch32 는 `CurrentEL`·`VBAR_ELx` 가 없고 진입이 **벡터 테이블 위치**다 | `stage_map.py:99-136` |
| 3 | 로드베이스 앵커가 "8바이트 정렬 포인터가 0 패딩 시작에 착지"뿐이다. AArch32 는 4바이트 리터럴 풀이다 | `stage_map.py:162-204` |
| 4 | 스테이지는 **컨테이너 파일 안의 범위**로만 표현된다. 매체에서 이전 스테이지가 적재하는 스테이지(LK, BL31, TEE)와 커널은 표현할 수 없다 | `stage_map.json` `file_range` |
| 5 | `arch` 가 단일 문자열이다. 한 체인에 AArch32 와 AArch64 가 섞이는 것을 표현할 수 없다 | `pipeline.js:67-71` |
| 6 | 엔트로피 7.5 이상을 `enc` 로 보고 스킵한다. MT 의 boot/recovery 커널은 암호화가 아니라 gzip 이다 (키트가 한 번 오판) | `stage_map.py:53-73` |
| 7 | 감시 PC 가 빈 값이다 (`base` 는 딕셔너리인데 `isinstance(base, int)`) | `run_full.sh:164-177` ([status](status.md) §6 의 1번) |

## 2. MT 체인 (SM-A136U 에서 확인된 것)

값은 **이 기기 한정**이다. 설계가 일반화하는 것은 값이 아니라 아래의 **종류와 도출 규칙**이다.

| 스테이지 | 아키텍처 | 적재 | 진입 | 진입 방식 | 근거 |
|---|---|---|---|---|---|
| 프리로더 | AArch32 | `0x200910` (컨테이너의 0x200 헤더를 뗀 페이로드 오프셋 0) | `0x201004` | QEMU 가 컨테이너를 적재 (BROM 은 건너뜀) | 로드베이스 [C] 두 앵커, 실행 [R] |
| BL31 | AArch64, EL3 | `0x48c00000` 영역 | `0x48c03000` (RVBAR) | 프리로더가 `RVBAR`(`0x0c53c900`)에 쓰고 `RMR` + WFI 로 warm reset 요청 → 머신이 WFI 스핀을 감지해 AArch64 CPU 를 reset | 값 [C], 호스트 로그 [R] (호스트 줄은 증거 불가) |
| TEEGRIS | AArch64 (추정) | `0x76a00000` | 미확인 | 프리로더가 TEE 인수를 준비 | 적재 [R], **EL 미확인** |
| LK | AArch32 NS | `0x48200000` | `0x48200000` (벡터 테이블) | 프리로더가 `[BLDR] jump to 0x48200000` 후 BL31 경유 | 로드베이스 [C] 자기재배치 스텁 리터럴, 점프 [R] |
| 커널 | AArch64 EL1 | `0x40080000` (KASLR 없음) | `0x40080000` | LK 가 SMC `0x82000115`(r1=진입) — **런타임에 직접 관측한 적 없음** | UART `[LK]jump to K64 0x40080000` [R], SMC 번호 [C] |

**근거 부족 (설계에서 사실로 쓰지 않는다):**

- 프리로더의 EL·보안 상태, TEEGRIS 의 EL (키트 서술 없음)
- ATF 이미지가 어느 파티션 어느 서브이미지에 있는지
- 프리로더 "SRAM" 은 키트가 만든 8 MiB 평면 RAM 이다 (소스 주석 "exact SRAM size not yet derived")
- 프리로더 컨테이너 헤더 형식: 키트 문서 세 곳이 서로 다르게 적었다 (MTK 헤더 `0x58881688`+0x200 / `EMMC_BOOT` / BRLYT). 형식 **미확인**
- 키트의 `STATIC.md`, `stage_map.json` 에는 이 5단 체인 사실이 **한 줄도 없다** (LK 한 스테이지만 수작업 기록). 최종 체인은 Ghidra·gdb 수작업으로만 얻었다

## 3. 설계

### 3-1. 스테이지의 출처 (`origin`)

| 값 | 뜻 | 예 | 도출 방법 |
|---|---|---|---|
| `container` | 컨테이너 파일 안에 있다 | 프리로더 | 정적 분석 (진입·로드베이스) |
| `medium` | 이전 스테이지가 매체 파티션에서 읽어 적재한다 | LK, BL31, TEEGRIS | 이전 스테이지의 로그·코드에서 **관찰한 적재 주소**와 파티션 이미지의 정적 분석을 교차 |
| `handoff` | 진입점이 이전 스테이지 코드 안에서 결정된다 | 커널 (SMC 인자) | 관측 (트레이스·로그) |

### 3-2. 스키마 확장 (v1 호환)

기존 필드(`name`, `state`, `base`, `file_range`, `entry_pc_file_offset`, `entry_stubs`)는 유지하고 아래를 **추가**한다.

| 필드 | 값 | 설명 |
|---|---|---|
| `arch` | `aarch32` \| `aarch64` | 스테이지별. 최상위 `arch` 는 첫 스테이지 값으로 유지 |
| `origin` | 3-1 | |
| `container` | 이미지 이름·헤더 형식·페이로드 오프셋 | `origin=container` |
| `partition` | 매체 파티션 이름 | `origin=medium` |
| `entry_pc` | 절대 주소 | **감시 대상과 검증 대상은 이 값 하나로 통일한다** (한계 7) |
| `entered_by` | `reset` \| `warm_reset` \| `smc` \| `branch` | |
| `anchors[]` | 앵커 종류와 값 | 로드베이스를 확정한 독립 근거 |
| `confidence` | `derived` \| `observed` \| `cross_checked` \| `unconfirmed` | `unconfirmed` 는 실행 불가로 표시. `observed` 는 "값을 관찰로 얻었다"는 뜻이다 |

예시 (한 스테이지, 필드만 보임):

```json
{"name": "lk", "arch": "aarch32", "origin": "medium", "partition": "lk",
 "load_base": "0x48200000", "entry_pc": "0x48200000", "entered_by": "branch",
 "anchors": ["self_relocation_literal", "copy_end_minus_header_size"],
 "confidence": "cross_checked"}
```

### 3-3. 도출 순서

| 단계 | 하는 일 | 선행 사실 | 기존 부품 |
|---|---|---|---|
| a | AP/BL tar 의 **구성품 전체 목록**을 기록하고 사용 여부를 표시한다 | — | (신설) 키트는 `sspm`, `scp`, `mcupm`, `spmfw`, `super` 를 "없다"고 세 번 오판했다 |
| b | 컨테이너 헤더를 **파싱**한다 (MTK `0x58881688`, `EMMC_BOOT`, GFH) 하고 파싱 근거를 기록한다 | a | (신설) 프로필 텍스트뿐. 프리로더 GFH 는 페이로드+0x600 이고 이것을 놓쳐 로드베이스가 0x600 어긋났다(약 20시간 손실, 우회 19개 무효) |
| c | 스테이지별 아키텍처를 판정한다 (벡터 테이블 ARM 모드로 깨끗이 디코드, CP15 `mcr`/`mrc`, Thumb 혼재) | b | `carve_disasm.py --arch arm32` (진입 점수 포함) |
| d | arm32 진입점: 벡터 테이블 위치 또는 crt0 | c | **로컬 수정** — 키트 run 19 의 `find_entry_stubs_arm32`. 패치 파일 입수 필요 ([roadmap](roadmap.md) 선행 과제) |
| e | 로드베이스를 **독립된 두 앵커가 한 값에 수렴**할 때만 확정한다 | d | **로컬 수정** — 키트 `derive_base_arm32` |
| f | 컨테이너 밖 스테이지는 이전 스테이지 로그·코드에서 적재 주소를 관찰하고 정적 도출과 교차한다 | e | (신설) |
| g | 진입 CPU 상태(arch, EL)를 스테이지별로 도출한다 | d | 기존은 `vbar_el*` 로 EL 도출. AArch32 는 모드(SVC/MON 등)로 |

로드베이스 두 앵커 (키트가 실제로 쓴 것):

| 앵커 | 내용 |
|---|---|
| (a) 자기재배치 스텁 | `mov r0,pc; sub r0,r0,#0x48; ldr r1,[pc,#0x24]; cmp; beq` 의 리터럴(`0x48200000`)과 복사 끝 리터럴(`0x48373e00`)의 차이가 헤더의 페이로드 크기 필드(`0x173ec0`)와 192바이트 이내로 일치 |
| (b) 리터럴 풀 | 절대 포인터가 가리키는 바이트가 문자열이거나 함수 프롤로그. 프리로더는 `*0x251078 == 0xc00` 과 crt0 점프 리터럴이 진짜 prologue 를 가리킴 |

**수렴하지 않으면** 기존 규칙(`미확정 — N단계에서 확정`)대로 기록하고 해당 스테이지를 실행 불가로 표시한다. 플러그인의 현행 앵커(BSS 0 패딩)가 프리로더의 0x600 오류를 잡았을지는 시험하지 않았다 (**미확인**).

### 3-4. 진입 관측

| 스테이지 | 증거 | 비고 |
|---|---|---|
| 프리로더, LK | UART 줄 | 규칙 7 에 따라 우리 머신이 낸 줄은 증거가 아니다 |
| BL31 | **트레이스 PC** (`entry_pc` 실행) | UART 증거가 없다. 호스트 줄 `warm reset to AArch64 …` 는 머신 진단이라 증거가 못 된다 |
| 커널 | UART `jump to K64` + 메모리 덤프의 커널 줄 | [goals-observation](goals-observation.md) |

## 4. 프로필 (`profiles/mediatek.yaml`) 변경안

프로필은 **값이 아니라 어디를 볼지**만 적는다.

| 항목 | 현재 | 변경 |
|---|---|---|
| `chain` | "TWO executable stages" | 5단(프리로더 → BL31 → TEEGRIS → LK → 커널)의 **종류**와 `origin` 만 |
| `container_format` | `vendor_header`, `0x58881688`, 0x200 | + GFH 위치(페이로드 오프셋), `EMMC_BOOT`, 형식 판정은 도출 |
| `entry_stub.arm32` | "NOT DEFINED" | 벡터 테이블, CP15 `mcr p15,0,rX,c12,c0,0`(VBAR), 모니터 모드 이탈 |
| `boot_medium.hci_kind` | `ufs` | 판정 규칙: DTB `msdc@… bus-width`, `ufshci` 의 `status`, 부트로더 로그 `[SD0] Initialized, eMMC45` ([boot-medium](boot-medium.md)). **구현에서는 `stage_map.json` 에 이 블록을 쓰지 않는다.** 판정은 `detect_medium.py` 가 하고 그 결과는 `STATIC.md` 와 `lu_manifest.json` 의 `medium` 에 적히며 `build_lu.py` 가 `lu_provenance.json` 에 옮긴다. 프로필의 `hci_kind` 는 `unknown` 이거나 힌트일 뿐이다 |
| `surface` | LK 셸/fastboot 도달이 목표 | `none` 허용. 마일스톤 사다리 ([goals-observation](goals-observation.md)) |
| `package` (신설) | `image_names` | AP/BL 구성품 이름 목록과 용도 (`preloader`, `lk`, `tee`, `dpm`, `param`, `up_param`, `efuse`, `sspm`, `scp`, `mcupm`, `spmfw`, `tzar`, `gz`, `pi_img`) |

## 5. 이 기기의 회귀 시험 기대값

플러그인이 같은 펌웨어(`A136USQSFDYJ1`)에서 이 값을 도출하면 도출기가 키트와 일치하는 것이다. **설계 근거가 아니라 시험 기대값**이다.

| 항목 | 기대값 |
|---|---|
| LK 로드베이스, 진입 | `0x48200000`, `0x48200000` (파일 오프셋 `0x274` 의 리터럴, `entry_pc_file_offset=512`) |
| 프리로더 로드베이스, 진입 | `0x200910`, `0x201004` |
| 커널 로드, 진입 | `0x40080000` |

## 6. 이번에 고치지 않는 것과 고칠 후보

| 항목 | 위치 | 처리 |
|---|---|---|
| `extract_boot_assets.sh` 폴백이 page size 를 `0x28` 에서 읽음 (규격은 `0x24`) | `:27` | 별도 수정 후보 |
| `static-analyzer.md` 의 carve 기준(4 MB + S-BOOT 등)이 arm32 기준(512 KB + LK 문자열)과 다름 | `static-analyzer.md:127-134` ↔ `carve_disasm.py:96-109` | 프롬프트가 `--arch arm32` 를 쓰도록 (0.29.0 부터 기준 묶음은 아키텍처가 아니라 `--family` 가 고른다. [status](status.md) §10-3) |
| 프리로더 컨테이너(2 MB)가 arm32 carve 기준을 통과하는지 | — | **문자열 기준으로는 통과하지 못했다.** 실제 4 MiB 프리로더에서 `--arch arm32` 의 LK 토큰 중 `preloader` 하나만 일치해 `is_full: False` 가 나왔다. 통합 단계에서 `carve_check` 가 **이미지 자신의 컨테이너 헤더**(페이로드 크기 필드, 또는 GFH 가 선언한 길이)도 읽도록 했다: 헤더가 확인되고 파일이 선언한 만큼 있으면 `is_full: True`(근거 `컨테이너 헤더`), 헤더가 파일보다 크면 carve 의심 그대로다. 실제 프리로더는 이제 통과한다 |

## 7. 구현에서 정해진 것 (0.28.0)

설계와 다르게 정했거나 설계에 없던 것이다. 파일은 `scripts/stage_map.py` 이고 현황은 [status](status.md) §10 의 P6 이다.

| 항목 | 구현 |
|---|---|
| 상태 어휘 | arm32 스테이지의 앵커가 수렴하지 않으면 `state: "unconfirmed"` (`load_base` · `entry_pc` 는 null, 후보 `base.candidates` 와 반려된 앵커 `base.rejected_anchors` 를 사유와 함께 남긴다). `state` 로 거르는 소비자는 이 스테이지를 건너뛴다. **arm64 는 v1 호환을 위해** 후보만 있거나 베이스가 없어도 `state: "exec"` 이고 `confidence: "unconfirmed"` 다 |
| 종료코드 | 3 은 **진입 시그니처를 하나도 못 찾았을 때만**이다 (GFH 가 선언한 점프, 페이로드 선두의 벡터 테이블, crt0). 시그니처는 찾았으나 앵커가 수렴하지 않으면 0 이다 |
| 앵커 세기 | §3-3 의 자기재배치 리터럴과 복사 끝 검사는 **한 앵커**다 (복사 끝 − 헤더 페이로드 크기가 192 바이트 이내이고 스텁의 `sub #imm` 이 자기 오프셋 + 8 과 같을 때만 인정). `cross_checked` 는 이것과 다른 앵커(리터럴 풀 착지 또는 GFH 적재 주소 − GFH 페이로드 오프셋)가 같은 값을 가리키고 어긋나는 유효 앵커가 없을 때다. §3-2 예시의 `anchors` 두 문자열은 구현에서는 한 앵커의 두 증거다 |
| 앵커 약함 | 프리로더의 두 번째 앵커는 crt0 가 점프하는 리터럴이 함수 프롤로그를 가리키는 **`jump_literal` 한 경로**로만 통과한다 (`strength` 에 그렇게 기록). 설계 §3-3 의 `*0x251078 == 0xc00` 값 검사는 이 펌웨어에만 맞아 구현하지 않았다 |
| 프리로더 진입 | GFH 가 선언한 PC(적재 주소 + 점프 오프셋)는 `0x201000` 이고 그 워드가 0(ARM `andeq`, 사실상 nop)이라, 구현은 앞의 0 워드를 최대 4개 건너뛰어 설계값 `0x201004` 에 맞춘다 (`declared_pc` · `skipped_zero_words` 를 남긴다). 건너뜀은 PC 만 바꾸고 `state` 는 바꾸지 않는다 |
| 컨테이너 | MTK 헤더(`0x58881688` + 확장 헤더 `0x58891689`), `EMMC_BOOT`(BRLYT 로 페이로드 시작 확인), GFH(`FILE_INFO` 를 페이로드 기준으로 스캔). 인식하지 못하면 `format: "unknown"`, `confidence: "unconfirmed"`. **페이로드 오프셋은 `0x200` 로 가정해 채우지 않는다** — 확정하지 못하면 null |
| 이름 | 컨테이너 헤더의 이미지 이름(LK 는 `lk`)이 프로필 힌트보다 앞선다. 키워드 적중이 2 미만인 힌트 이름은 버린다 |
| 호출 단위 | **이미지 하나당 한 번 실행한다.** 첫 이미지는 `--origin container`, 이후는 `--origin medium --partition <이름>`. 각 실행이 스테이지를 0 부터 매기므로 **`stage_map.py --merge <지도>... --out stage_map.json`** 으로 체인 순서에 맞춰 합친다 (번호를 0 부터 다시 매기고 스테이지마다 `image` 를 적을 뿐 다시 도출하지 않는다). BL31 · TEE · 커널(`origin: handoff`)은 도출하지 않는다 |
| 추가 출력 | 최상위 `schema_version` · `arch_supported` · `container`, 스테이지별 `entry_kind` · `entry_isa` · `partition`, `base.load_base_hex` · `anchor_kinds`. 최상위 `arch` 는 v1 어휘(`arm64` · `arm32`), 스테이지별 `arch` 는 `aarch64` · `aarch32` |
| 범위 | arm32 스테이지 범위는 페이로드 시작부터 파일 끝까지다 (0xFF·0 꼬리를 자르지 않음). 한 컨테이너 안의 여러 arm32 스테이지, arm32 의 엔트로피 분할(gzip ≠ 암호화 한계), §3-3 g 의 진입 CPU 모드는 **구현하지 않았다** |
| `--detect-arch <경로>` | 이미지 하나의 아키텍처만 묻는 호출이다 (지도를 만들지 않는다). **정확히 한 줄 JSON** `{arch: arm32\|arm64\|unknown, entry_signature: gfh\|vector_table\|crt0\|stub:<이름>\|none, basis: [근거 줄], confidence: derived\|cross_checked\|unconfirmed}` 을 stdout 에 내고 종료코드 0 이다. 2 는 파일을 읽지 못함, 64 는 이미지나 `--merge` 와 함께 쓴 호출 오류다. 기존 판독기(컨테이너 헤더, GFH, 벡터 테이블·crt0, 자기재배치 스텁, AArch64 `CurrentEL`+`VBAR` 스텁)를 그대로 쓰고 **구조적 시그니처가 있어야만** 이름을 댄다 (바이트 통계만으로는 정하지 않는다). 증거는 종류별로 센다(헤더 · 진입 코드 · 코드 앵커 · 패턴 빈도). 패턴 빈도(`stp x29,x30`, `ret`/`blr`, ARM `push`/`pop`/`bx lr`)는 인코딩의 고정 비트에서 나오는 우연 확률과 비교하고 Thumb 은 세지 않는다. 종류 둘 이상이 일치하면 `cross_checked`, 하나면 `derived`. **`unknown` 은 정직한 답이다:** 시그니처가 없거나, 두 ISA 의 시그니처가 다 있거나, 통계가 시그니처를 뚜렷이 반박할 때다. 구현 담당자가 보고한 결과: 실제 LK 는 arm32 · `vector_table` · `cross_checked`, 프리로더는 arm32 · `gfh` · `cross_checked`, 헤더만 있는 boot 이미지는 `unknown` (**실제 이미지는 `SBOOT_FIXTURES` 로 가리킬 때만 시험되고 이 문서 개정 때는 돌리지 못했다**). 합성 AArch64 이미지는 `arm64` · `stub:currentel_vbar_el3`, 무작위 바이트는 `unknown` 이다 (무작위 64 KiB 로 다시 확인했다). 32 MiB 파일은 약 4.5 초라고 보고됐고 스캔은 앞 16 MiB 까지다 |
| 임계값의 근거 | 패턴 임계(16회, 우연 확률의 16배)는 **실제 AArch32 이미지 둘과 합성·무작위 입력**으로 맞췄다. **실제 AArch64 부트로더로는 맞추지 못했다.** `COPY_END_TOLERANCE`(192)의 주석도 이제 "한 이미지로 맞춘 값이며 다시 볼 것"이라고 적는다 (동작은 그대로) |
| `extract_boot_assets.sh` | 비대화형이고 멱등이다. 새 자산은 `fw/.stage.<pid>` 에서 만들고 boot.img 해석이 끝난 뒤에만 `fw/` 로 옮기므로 실패하면 `fw/` 는 이전 그대로다. `fw/_boot` 를 남기지 않고, 폴백 파서는 선언보다 짧은 boot.img 를 거부하고(종료코드 3), `xxd` 가 필요 없고(`od`), 커널은 gzip 매직으로 가린다. 종료코드: 0 적재, 1 인자 부족, 2 입력 없음, 3 boot.img 해석 실패, 4 super 만 못 풂(boot 쪽은 이미 `fw/`). 마지막 줄은 고정 형식 `assets: image=<0\|1> dtb=<0\|1> initrd=<0\|1> super=<none\|raw\|sparse>`. **파이프라인이 Analyze 앞에서 이것을 부른다** (F2 이상, `02_unpacked/boot.img` 가 있을 때). 사용자에게 부르라고 하지 않는다 |
| 확인 범위 | **한 기기의 이미지 둘(LK, 프리로더)** 과 합성 입력. 실제 이미지의 값(LK `0x48200000` · 파일 오프셋 `0x274` 의 리터럴, 프리로더 `0x200910`)은 §5 의 기대값과 일치했다. 헤더 레이아웃은 참조 이미지에서 읽은 것이다 |
