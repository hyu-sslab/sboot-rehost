# 검증 설계 (MT)

MT 에서 `verify.py` 를 어떻게 바꾸는가. 현행 코드는 Exynos·UFS·단일 UART 콘솔을 전제로 짜여 있다.
근거는 (1) 키트의 검증 기록, (2) 저장소 코드에 합성 입력을 넣은 실험(QEMU 실행 없음), (3) PR #3 전후 비교, (4) 재현 실행의 원문이다.

## 1. 원칙

목적은 하나다. **머신이나 에이전트가 만들어 낸 콘솔이 진짜 부팅으로 읽히지 않게 한다.** 게이트 3항(소스 negative, 출력 출처, 입력 출처)과 참고 지표라는 구조는 유지한다. MT 에서 달라지는 것은 아래 넷이다.

| # | 변화 | 문서 |
|---|---|---|
| 1 | 콘솔이 UART 한 파일이 아니라 **UART + 메모리 덤프** | §3, [goals-observation](goals-observation.md) |
| 2 | **검증 자체가 우회**되어 있다. 판정 문구에 병기해야 한다 | §7, [bypass-policy](bypass-policy.md) |
| 3 | 펌웨어 구성품이 압축·파일시스템 속에 있어 **증거 준비 단계**가 필요하다 | §4 |
| 4 | 머신 소스에 문자열이 **문자 배열·바이트 배열**로 들어올 수 있다 (키트에서 실제로 발생) | §2 |

## 2. 현행 `verify.py` 가 MT 키트에서 보인 것

| 항목 | 키트 결과 | 실제 품질 |
|---|---|---|
| 게이트 1 소스 negative | 통과 | **구멍이 있다.** 키트 1차 검증에서 스크립트는 통과시켰으나 verifier 에이전트가 소스를 읽어 `logging`(문자 분할 리터럴), `DV6DAB`(바이트 배열)를 잡아 **UNVERIFIED** 로 내렸다 |
| 게이트 2 출력 출처 | 통과 (99.2%) | 단어 단위 98% 라서 5,084단어 중 101개까지 미발견이어도 통과한다. 줄 단위 대조는 두 번 했는데 미통과 비율이 0.8%(1차)와 약 30%(2차)로 **판정 기준이 없어** 방식에 따라 달라진다 |
| 게이트 3 입력 출처 | 통과 | 함수명 5개(`rx_seed` 등)의 호출 형태만 본다 |
| 참고 4 체인 PC | FAIL | 감시 PC 목록이 항상 빈 값이라 **MT 와 무관하게 통과할 수 없다** |
| 참고 5 검증 양방향 | FAIL | 입력 `avb_negative.txt` 를 만드는 코드가 플러그인에 없다 |
| 참고 6 이중 구동 | FAIL (오탐) | 정규식이 `sda` 전용이고 결과에 "UFS 컨트롤러 미완성" 라벨이 붙는다 |
| 참고 7 우회 기록 | 통과 | 줄 수만 센다. 표 행과 기록의 대응을 보지 않는다 |

### 게이트 1 합성 실험 (저장소 코드 그대로 실행)

| 입력 | 콘솔 | 결과 | 이유 |
|---|---|---|---|
| `uart_puts("Starting kernel...\n")` | `Starting kernel...⏎` | **놓침** | 리터럴 원문에 `\n` 두 글자가 남아 콘솔과 일치하지 않는다 |
| `{'l','o','g','g','i','n','g',0}` | `logging` | **놓침** | 따옴표 리터럴만 본다 (키트 1차 UNVERIFIED 의 원인) |
| `{0x44,0x56,0x36,0x44,0x41,0x42}` | `DV6DAB` | **놓침** | 바이트 배열 |
| `printf("Linux version…\n")`, `fprintf(stdout, …)` | 있음 | **면제됨** | `HOST_DIAG` 가 `printf`/`fprintf` 를 호스트 진단으로 지운다. 그러나 하니스는 QEMU stdout 전체를 콘솔 파일에 쓴다 (`uart_harness.py:154-164`) |
| `"Linux " "version 4.14.186"`, `"# "`, `"OK"` | 있음 | 일부만 | 인접 리터럴이 따로 조각나고, 6자 미만은 아예 안 본다 |
| 직접 버퍼 쓰기 `s->rx[...]=...; qemu_chr_be_write(...)` | | 게이트 3 **놓침** | 함수명 5개의 호출 형태만 본다 |

## 3. 입력 정의

| 항목 | 현행 | 변경 |
|---|---|---|
| 콘솔 | `07_logs/console_*.txt` 중 mtime 최신 (`find_console`) | **게스트 콘솔** = `uart` + `memdump`. 호스트 stderr 줄(`qemu-system-aarch64: info: …`)은 **제외**한다 |
| 트레이스 | `~/rehost/_traces/run_*.log` 와 `07_logs/run_*.log` 를 합쳐 mtime 최신 (`find_trace`) | **워크스페이스·회차에 묶는다.** 키트 verdict 의 트레이스(`run_8.log`)는 이번 실행의 것이 아니었다 |
| 머신 소스 | `06_machine/*.c` 전부 | **실제로 빌드된 소스만.** 키트 verdict 는 폐기된 `machine_preloader_v1_base200f10.c`, `machine_full.c` 까지 읽었다 |
| 헤더 | 읽지 않음 | `*.h`, `*.inc` 포함 |

**호스트 줄을 섞으면 거짓 적발이 난다 (재현 실행에서 실측).** `console.txt` 에는 호스트 진단 5,183줄이 섞여 있고, 그대로 게이트 1 에 넣으면 우회 설명 문자열이 머신 소스 리터럴과 일치해 **65건이 적발**된다. 호스트 줄을 제거하면 통과한다. 따라서 "게스트 콘솔"의 정의가 게이트의 입력 계약이다.

## 4. 증거 준비 단계

키트의 `verify_prep.py`(185줄)가 하던 일을 플러그인의 단계로 둔다.

| 작업 | 이유 |
|---|---|
| 커널 gunzip, 램디스크 해제 | 커널 문자열이 압축되어 있어 raw 검색에 걸리지 않는다. 재현 실행에서 boot.img 의 gzip 커널을 풀어야 배너가 나왔다 |
| super(LP)에서 system/vendor 추출, capex → 원본 APEX | 콘솔에 나오는 사용자 공간 문자열은 파일시스템 안에 있다 |
| 큰 파일을 조각으로 평탄화 (키트: 1.2 GB 를 120 MB 조각 11개) | `firmware_images()` 가 최상위 파일, 128 MB 이하만 읽는다 (설계 시점의 `verify.py:484-506`. 지금 한도 `IMAGE_MAX` 는 `verify_gates.py` 에, `firmware_images()` 는 `verify.py` 에 있다) |
| 콘솔 정규화 R1~R3 | 삭제·치환만, 원본 보존 ([goals-observation](goals-observation.md) §8-3) |
| 참조 집합에서 `synthesized`·`forged` 제외 | 우리가 만든 바이트가 근거가 되지 않게 ([boot-medium](boot-medium.md) §3) |

대안: `firmware_images()` 를 재귀 + 압축 해제 + 파일시스템 추출로 바꾸거나, 사전 단계 스크립트를 둔다. **사전 단계 스크립트를 권고**한다 (`verify.py` 를 작게 유지, 시험 용이).

## 5. 게이트 재설계

### 5-1. 게이트 1: 소스 negative

| 항목 | 설계 |
|---|---|
| 방식 | **C 렉서 기반.** 정규식 문장 제거를 폐기한다 |
| 단계 | 주석 제거 → 토큰화(문자열 리터럴, 문자 리터럴, 식별자, 구두점; `'"'` 와 이스케이프 처리) → 호출 단위 분류(호출 이름 + 균형 괄호, 종결자 `;` 는 괄호 깊이 0 에서) → 리터럴 수집 |
| 탐지 확대 | 이스케이프 해석(`\n`), 인접 리터럴 연결, 문자 목록 `{'l','o','g'}`, **ASCII 로 읽히는 숫자 바이트 배열**(4바이트 이상), ASCII 로 읽히는 32/64비트 상수 (`0x4e6f475a` 등) |
| 짧은 조각 | 6자 미만 조각은 오탐이 많으므로 **콘솔 한 줄 전체가 리터럴과 일치**하는 경우를 따로 본다 |
| 호스트 진단 면제 | `error_report`, `info_report`, `warn_report`, `qemu_log*`, `fprintf(stderr, …)` 만. **`printf`, `fprintf(stdout, …)` 는 면제하지 않는다** |
| 추가 검사 | ① 머신이 **pstore 영역에 쓰는 코드가 없을 것** (영역은 [machine](machine.md) §6-6 에서). ② 게스트 UART TX 경로가 **한 곳**일 것 (키트 verifier 가 `uart_write()` 한 곳임을 확인) |
| 대상 | 빌드 산출물에 들어간 소스 목록. 낡은 파일 제외 |
| 에이전트 | 정적 탐지기가 못 잡는 영역은 verifier 가 직접 읽는다. 키트에서 실제로 UNVERIFIED 를 만든 주체이므로 역할을 유지한다 |

### 5-2. 게이트 2: 출력 출처

| 항목 | 설계 | 상태 |
|---|---|---|
| 단위 | **줄 형태**(숫자 치환 후)와 n-gram. 단어 집합은 보조 | 결정 필요 (Q4) |
| 판정 | 단일 비율이 아니라 **미발견 형태의 전수 목록 + 분류**(런타임 조립 / 서식 + 함수명 / 지어낸 것 의심)와 분류별 상한. 키트의 2차 대조는 6,221 형태 중 1,839개(37,179줄, 대부분 `[Thermal/TZ/CPU]%s` + `__func__`)가 서식 + 함수명 조각이었다 | 결정 필요 |
| 참조 집합 | §4 의 준비 단계 산출물 | |
| 약점 명시 | 영문 단어는 1.2 GB 이미지 어디에든 있어서 **지어낸 콘솔도 단어 단위로 99% 근처가 나올 수 있다.** "줄 단위로 전부 확인했다"고는 말하지 않는다 | |

### 5-3. 게이트 3: 입력 출처

| 항목 | 설계 |
|---|---|
| 확장 | 직접 RX 버퍼 쓰기, `qemu_chr_be_write`, 타이머 콜백에서의 쓰기, **모니터 명령**(`sendkey`, `chardev-send-break`) |
| 허용 | 모니터는 `pmemsave` 만. 호출 목록을 하니스 소스에서 확인한다 |
| MT 의 입력 | MT 의 "입력"은 UART RX 가 아니라 **GPIO 키·충전기·배터리 ADC 값**(`REHOST_LOG_KEY`, PMIC `0x2a` bit3, AUXADC)이다. 머신이 이 값을 정해 LK 가 "키 안 눌림"으로 부팅한다. 게이트 3 이 말하는 "머신이 자기에게 명령을 줌"과 종류가 다르다. **환경 입력 모델**로 별도 기록하고 게이트로 두지는 않는다 |

## 6. 참고 지표 재설계

| # | 지표 | 변경 |
|---|---|---|
| 4 | 체인 PC 트레이스 | ① **감시 PC 버그 수정**: `stage_map.json` 의 `base` 는 딕셔너리인데 `isinstance(base, int)` 로 걸러 목록이 항상 비어 있다. ② 감시값과 검증값을 **`entry_pc` 하나로 통일**한다 (현행은 감시가 `base`, 검증이 `base + entry_off - lo`). ③ 컨테이너 밖 스테이지(LK, BL31)는 `origin: medium` 의 관측 진입 PC 로. ④ 혼합 CPU 에서는 스테이지의 `arch` 에 해당하는 CPU 의 PC 를 본다. `-d in_asm` 의 주소 표기(제로 패딩 여부)와 부분문자열 매칭의 일치는 **미확인** |
| 5 | 검증 양방향 | **음성 시험을 자동으로 만든다.** 검증 후단에서 vbmeta 1바이트를 훼손한 이미지로 회차를 한 번 더 돌려 그 콘솔을 `07_logs/avb_negative.txt` 로 남긴다. 현행은 파일을 읽는 코드뿐이다. **검증이 스텁된 MT 에서는 훼손해도 실패가 나오지 않는 것이 곧 위조의 증거**이므로 §7 의 판정에 쓴다. 승격 여부는 결정 필요 (Q5) |
| 6 | 스토리지 이중 구동 | 정규식에 `mmcblk\d+: p\d+` 추가. 결과의 `ufs_controller` 라벨 제거. "같은 모델 위에서 두 드라이버가 구동"이라는 개념은 유효 |
| 7 | 우회 기록 | 줄 수 외에 **표 행 ↔ 기록 1:1 대응**, "(기록 없음)" 반려 ([bypass-policy](bypass-policy.md) §4) |

그 밖의 입력 결함(설계 시점): 파이프라인이 `--surface`, `--input-token` 을 넘기지만 통합 경로 `verify_full` 은 읽지 않았고(읽는 곳은 옛 `verify_track1`, `verify.py:292-311`), `--verify-ok-token` 은 아예 넘기지 않았다(`pipeline.js:1794-1796`). 그래서 항목 5 는 기본 토큰 `"verify"` 부분문자열에 의존했다. **지금은** `verify_full` 이 `--surface` · `--input-token` 을 게이트 3 에 읽고, 옛 `verify_track1` · `verify_track2` 는 0.29.0 에서 지웠다 ([status](status.md) §6 의 4행 · §10-3).

## 7. 검증 우회 보고 (신설)

게이트가 아니라 **판정 문구에 반드시 병기**하는 항목이다. 게이트로 두면 MT 가 영원히 `UNVERIFIED` 가 되어 출처 검증의 의미(콘솔이 펌웨어에서 나왔는가)가 흐려진다.

| 탐지 신호 | 방법 |
|---|---|
| (a) 우회 장부의 검증 우회 행 | 표지 F, 또는 사유에 `avb`, `digest`, `memcmp`, `unlock`, `verifiedboot`, `sbc` 가 든 패치 행 |
| (b) 매체의 위조 | 매니페스트 `kind: forged`, AVB 푸터 매직(`AVBf`) |
| (c) 펌웨어 자신의 상태 로그 | 보안 활성화 · 잠금 상태 · 검증된 부팅 상태 · 해시 불일치를 말하는 **그 펌웨어의 문자열**의 유무 (게스트 콘솔에서 읽음). 문자열은 스크립트가 아니라 static-analyzer 가 도출하는 `status_tokens.txt`(와 `--status-token`)에서 온다. 파일이 없으면 찾지 않았다고 보고가 말한다 |
| (d) 이미지 수정(I) | 매체 매니페스트의 `modified` 항목 |
| (e) 음성 시험 | 훼손해도 실패가 안 나오면 우회 |

재현 실행(그 한 기기)에서 (c) 가 실제로 잡았을 것: `[LIB] NS-CHIP`, `[SBC] sbc_en = 0`, `[SEC_POLICY] lock_state(default) = 0x4`, `[AVB20] lock_state = 0x2`, `androidboot.verifiedbootstate=orange`. 이것들은 **펌웨어의 문자열이지만 머신이 분기를 바꿔 고른 값**이다 (verifier 가 지적한 `verifiedbootstate` 사례).

판정 문구:

```
VERIFIED (출처 검증 통과) · 검증 우회 N건 · verify_ok: reached_bypassed
```

## 8. 판정 구조와 export

| 항목 | 현행 | 변경 |
|---|---|---|
| 판정 | `VERIFIED` / `UNVERIFIED` (게이트 3/3) | 유지. §7 의 보고 필드를 추가 |
| 마일스톤 | 판정과 별도 | 유지. `--target` 은 라벨뿐이라 판정에 쓰지 않는다 (`verify.py:716-717`) |
| `export` 완료 조건 | "`VERIFICATION.md` 가 6/6 REAL" (`SKILL.md:19, :128`) | **"게이트 3/3 + 목표 마일스톤 도달 + 검증 우회 표기"** 로 고친다. 현행 문구는 `VERIFIED` 구조와 어긋나 MT 키트의 export 를 막는다 |
| MT 키트 | `sboot.bin` + `lu0.img` 구조 (`make_export.sh`) | 펌웨어를 포함할 수 없는 기기(저작권, 9.2 GB)용 `MODE=mtk` 분기 |

## 9. PR #3 처분

| 항목 | 내용 |
|---|---|
| 변경 | `HOST_DIAG`, `QEMU_NAMING` 의 꼬리 `[^;]*;` → `(?:"(?:[^"\\]\|\\.)*"\|[^;])*;` |
| 고치는 것 | 호스트 진단 문장 안의 문자열에 든 `;` 가 문장 끝으로 오인되어 **따옴표 짝이 뒤집히는** 결함. 기존 코드는 이 경우 위조 출력(`"S-BOOT # "`)을 놓친다 (실측) |
| 새로 만드는 것 | ① 문자 리터럴 `'"'` 가 있으면 그 뒤의 위조 출력을 **놓친다** (기존 코드는 적발). ② 종결자가 없는 입력에서 **지수 시간**: n=16 에 1.1초, n=18 에 7.7초, n=20 에 20초 초과 (기존 0초) |
| MT 키트에 대한 영향 | 없다. 판정이 같고 남은 리터럴 집합이 같다 (101개) |
| 처분 | **그대로 병합하지 않는다.** 게이트 1 은 §5-1 의 렉서 설계로 대체하고 PR 의 사례를 회귀 시험으로 채택한다. 게이트 1 은 거짓 음성이 곧 위조 통과이므로 낮은 확률의 새 거짓 음성도 구조 결함이다 |
| 후속 | 작성자(`ghazard8572`)에게 피드백을 남길지는 사용자가 결정한다 (Q9). GitHub 에는 아무것도 남기지 않았다 |

## 10. 시험 계획

| 회귀 사례 | 출처 |
|---|---|
| 호스트 진단 문자열 안의 `;` 뒤의 위조 출력 | PR #3 (사례 A) |
| 호스트 진단 안의 문자 리터럴 `'"'` 뒤의 위조 출력 | 이 설계 (사례 B) |
| 종결자 없는 입력의 시간 상한 | 이 설계 (n=20 이 1초 이내) |
| `\n` 이스케이프, 문자 배열, 바이트 배열, 인접 리터럴, 6자 미만, `printf`, 직접 RX 쓰기 | 합성 실험 (조사 노트 `g1test/t1~t6`) |
| `logging`, `DV6DAB` 재현 | 키트 1차 UNVERIFIED |
| 호스트 줄 혼입 시 65건 거짓 적발, 제거 시 통과 | 재현 실행 |
| 두 번째 스냅샷에만 배너가 있을 때 병합 후 판정 | 재현 실행 스냅샷 |

게이트를 코드에서 **별도 모듈로 분리**해 단위 시험이 가능하게 한다 (현행은 `verify.py` 안의 정규식 상수).

## 11. 구현에서 정해진 것 (0.28.0)

설계와 다르게 정했거나 설계에 없던 것이다. 게이트 논리는 `scripts/verify_gates.py`, CLI 는 `scripts/verify.py` 이고 현황은 [status](status.md) §10 의 P4 다.

| 항목 | 구현 |
|---|---|
| 게이트 1 면제 | `error_report` · `info_report` · `warn_report`(그리고 `_once` 변형) · `qemu_log` · `qemu_log_mask` · `fprintf(stderr, …)` 만이다. **전에 면제였던 `error_setg` · `assert` · `g_assert` 는 더 이상 면제가 아니다.** QEMU 객체 이름 붙이기(`memory_region_init*` · `object_property_*` · `qdev_*` · `sysbus_*` · `mc->desc` 등)는 전처럼 면제 |
| UART 송신 | UART 송신 호출 지점이 **둘 이상**이거나 stdout 에 쓰는 코드(`printf` · `puts` · `putchar` · `write(1,…)` · `fprintf(stdout,…)`)가 있으면 실패. **0 곳이면 통과**하고 알림만 낸다 (머신이 QEMU 의 기본 시리얼 장치를 쓸 수 있다) |
| 숫자 목록 | 문자·십진 목록은 2자부터, `0x..` 바이트 표는 인쇄 가능한 연속 4바이트부터 글로 읽는다. 32·64비트 상수는 양쪽 바이트 순서로 본다. 6자 미만 리터럴은 콘솔의 한 줄 전체와 같을 때만 센다 |
| pstore 보호 | 보호 범위(`--protected-ranges` 또는 `memdump_plan.json`) 안의 **정수 상수가 하나라도 있으면** 실패 (참조일 뿐 쓰기를 입증한 것은 아니다). `base + offset` 처럼 계산된 주소는 못 본다 |
| 게이트 2 | 통과 기준은 **단어 비율 그대로**다. 줄 형태 비교는 미발견 형태를 `runtime_assembled` · `format_plus_function` · `suspicious` 로 분류해 **보고만** 하고(의심은 ⚠ 표시, 게이트를 내리지 않음) 분류별 상한은 두지 않았다 (roadmap Q4 는 열려 있다). 시간 예산 120초(`--shape-budget`) 안에 비교하지 못한 형태는 `unchecked` 로 센다 |
| 게이트 3 | 5개 함수 이름 외에 `qemu_chr_be_write`, chardev 콜백 밖(타이머 콜백 포함)의 수신 버퍼 쓰기, 자기 수신 콜백의 직접 호출, 하니스 소스의 `pmemsave` 외 모니터 명령(`stop` · `cont` · `quit` 포함)을 잡는다. `--input-token` 은 통합 경로에서도 읽고, 토큰이 리터럴 전체로 나올 때만 적발한다 |
| 입력 | `find_console` · `find_trace` 는 mtime 이 아니라 **가장 큰 회차 번호**를 고른다. `~/rehost/_traces` 를 읽지 않아 시험이 `--trace` 를 넘긴다. 읽는 소스는 `qemu_targets.txt` 가 말하는 빌드된 파일이고, 낡은 파일은 이름을 밝힌다 |
| 참고 5 | `make_negative_image.py` 가 매체 사본의 vbmeta 파티션(또는 지정한 파티션)의 한 비트를 뒤집는다 (GPT 가 없으면 매니페스트의 `lba`). 돌린 적이 없으면 **"입증하지 못함"** 이고 우회로 세지 않는다 |
| 참고 7 / `check_change.sh` | 부작용 비움 · `(기록 없음)` · 메타 어휘 · 표 행 대응을 **이번 회차에 새로 쓰거나 고친 기록**에만 적용한다 (스냅샷 때의 사본 `08_docs/.record/pre_ledger.md` 와 비교). 옛 이력 때문에 모든 회차가 반려되지 않게 하려는 것이다. 태그와 중복 `#id` 검사는 전체에 적용한다. **기록이 한 건도 없는 장부가 전에는 통과했다**(`count_field` 가 `0\n0` 을 냈다) — 이제 반려한다 |
| 검증 우회 신호 | 장부 행은 `대상` · `이유` 의 `avb` · `digest` · `memcmp` · `unlock` · `verifiedboot` · `sbc` 도 본다 (키트 장부에서 5행). 펌웨어 보안 상태 토큰은 스크립트에 없다: static-analyzer 가 도출하는 `status_tokens.txt` 와 `--status-token` 에서만 오고, 파일이 없으면 찾지 않았다고 보고한다 ([status](status.md) §11-C C11). 건수와 신호는 `verdict_script.json` 의 `verify_bypass {count, signals[], status, hash_engine}` 이고 `verdict_label` 에 `verify_ok: reached_bypassed` 가 들어간다 |
| 하드웨어 해시 선행 조건 (`hash_engine`) | `verify_gates.py` 의 `hash_engine_state` 가 `STATIC.md` 의 `hash_engine` 행(표 행 `\| hash_engine \| hardware \| <0x… 근거> \|` 또는 한 줄 `hash_engine: hardware (evidence: …)`)을 읽는다. 사용할 수 있는 행은 값이 `hardware`·`software` 이고 근거 칸에 `0x` 리터럴이 있고 코드 펜스 밖이며, 여러 줄이면 마지막이 이긴다. **장부 검사**(`check_change.sh` 가 부른다)는 이번 회차에 새로 쓰거나 고친 표지 `F` 항목이 해시·다이제스트·서명(`HASH_WORDS`)을 말하고 종류 `M` 이 아닌데 `hardware` 행이 없으면 종료코드 2 로 반려한다 (`hash_engine_row_missing`). **보고**는 `verify_bypass.hash_engine {row, status, value, evidence, line, conflict, needed_by[], unbacked[]}` 이고 건수를 늘리지 않으며 게이트는 셋 그대로다. 참고 7 은 같은 규칙을 장부 전체에 적용한다 (기준선이 없어 옛 기록도 결함으로 보인다. 막지 않는다). **확인하지 않는다:** 누가 행을 썼는지, (a) 의 실현 불가, `HASH_WORDS`(hash · digest · signature · rsa · sha · 해시 · 다이제스트 · 서명)가 없는 기록 |
| 주소 창 표 (참고 8) | 혼합 아키텍처 머신(머신 소스에 `handoff_tick`)만 대상이다. `verify_gates.py` 의 `address_windows_report` 가 `STATIC.md` 의 "address windows"(또는 주소 창) 제목 아래 표, 또는 헤더에 `base` · `size` 와 템플릿 열이 더 있는 표를 찾아 `verdict_script.json` 의 `address_windows {applicable, status, windows, tables, missing_columns, security_effect_empty, security_effect_true, note}` 로 보고한다. `status` 는 `present` · `columns_incomplete` · `missing`. **참고 지표이고 판정과 게이트 수는 바뀌지 않는다** |
| 증거 준비 | `verify_prep.py` 는 gzip(그리고 xz · bzip2, 후자는 미시험)을 풀고 큰 파일을 겹치는 조각으로 나눈다. R2 는 `BOOTPROF` 가 아니라 `symbol+0xoff` 모양 같은 **구조**로 판정한다. **super(LP) 추출 · 램디스크 파일 추출 · lz4 · zstd 는 구현하지 않았다** |
| 한계 | 호출을 가로지르는 문자열 조립, 문자 하나씩 출력, 런타임에 풀리는 문자열, 계산된 pstore 주소, 소스 밖 매크로는 정적으로 못 따라간다. verifier 가 읽는다. 전체 참조 집합(수 GB)에서의 게이트 2 는 실행하지 못했다 |
