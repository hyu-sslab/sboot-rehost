# 부팅 매체 (MT, eMMC)

eMMC 부팅 매체를 어떻게 판정하고 합성하는가. 현행 `build_lu.py`(UFS 합성 GPT)와 키트의 `mkemmc.py`·`patch_emmc.py` 를 비교해 설계한다.

## 1. 현행과 키트

| 항목 | 현행 `build_lu.py` | 키트 `mkemmc.py` / `patch_emmc.py` |
|---|---|---|
| 구조 | GPT 하나 (보호 MBR + 헤더 2벌 + 128×128B 엔트리), 블록 4096 기본 | GPT 50개(`pit`, `userdata` 포함) + **PIT** + **`boot_para`** + 위조 체인 + 0 채움 + 실제 super + 포맷된 userdata |
| 파티션 이름 | manifest 의 `name`, 기본 레이아웃에 삼성 이름(`keystorage`, `param`, `up_param`) | LK 가 이름으로 조회하는 대로 (PIT 는 대/소문자 두 철자) |
| 부트로더 입력 | PARAM 파티션에 UART 커맨드라인 변형 기록 | `param.bin`, `up_param.bin` 은 BL 원본 그대로 (커맨드라인을 바꾸지 않음) |
| 크기 | `total_bytes` 고정 | 9,244,262,912 B (9.2 GB) |
| 컨트롤러 | UFS HCI (`storage_hci.c.tmpl`, Exynos 식별자) | **MSDC0 + eMMC** (`msdc@11230000`, bus-width 8) |
| 이미지 수정 | 없음 | vendor 15블록 수정 + dm-verity FEC 무력화 |

## 2. 매체 종류 판정

| 순위 | 근거 | 이유 |
|---|---|---|
| 1 | **부트로더 UART 로그의 매체 초기화 줄** (`[SD0] Initialized, eMMC45`, 재현 실행 [R]) | 부트로더가 실제로 초기화한 쪽이다 |
| 2 | DTB `msdc@… bus-width`, 부트로더가 읽는 파티션 표 | 정적 근거 |
| 3 | DTB `ufshci` 노드 | **단독 근거가 될 수 없다.** SoC 공용 노드일 뿐 호스트가 생성되지 않을 수 있다. 커널 로그 `Null ufs_mtk_hba` |

키트는 `ufshci` 노드를 보고 UFS HCI 를 먼저 만들었다가 정지점이 바뀌지 않아 되돌렸다. 프로필의 `hci_kind: ufs` 고정(`mediatek.yaml:82` 근처)을 판정 규칙으로 바꾼다 ([stage-map](stage-map.md) §4).

## 3. 매니페스트 확장

`lu_manifest.json` 항목에 **출처 종류**를 추가한다.

| `kind` | 뜻 | 예 | 검증 참조 집합에 포함 |
|---|---|---|---|
| `firmware` | 펌웨어에서 온 바이트 | `boot`, `lk`, `preloader`, `super`, `vbmeta*`, `tee`, `dpm`, `param`, `up_param`, `efuse` | **예** |
| `zero` | 0 채움 | `misc`, `metadata`, `persistent`, `efs`, `seccfg`, `proinfo`, `nvram`, `frp` 등 LK 가 이름만 확인하는 파티션 | 아니오 |
| `synthesized` | 우리가 만든 구조 | GPT, PIT, `boot_para`, 포맷된 userdata(ext4) | **아니오** |
| `forged` | 위조 | `prism`/`optics` 의 AVB 체인 푸터 | **아니오** |

- 참조 집합에서 `synthesized`/`forged` 를 빼는 이유: 우리가 만든 바이트가 "펌웨어에 있는 문자열"의 근거가 되면 게이트 2 가 자기 자신을 확인한다. 합성 매체가 128 MB 미만이면 현행 `firmware_images()` 가 참조 집합에 넣는다 ([verification](verification.md) §4).
- 추가 필드: `lba`(고정 위치. `boot_para` 가 필요), `size`, `vendor`(예: `samsung` — PIT 는 Samsung 의 Odin 표다).
- Samsung 특정(PIT, `boot_para`, CSC 체인 `prism`/`optics`, `up_param`)은 **MT 일반이 아니다.** 프로필의 벤더 확장으로 분리한다. 키트 우회 분류에서 D(Samsung 특정) 14건이 이에 해당한다.
- **분담:** 플러그인은 매니페스트 기반 합성기(GPT, 0 채움, 펌웨어 바이트 배치)와 가이드([runbook](runbook.md) S4)를 제공한다. 벤더 구조(PIT, `boot_para`, 위조 체인)는 에이전트가 **펌웨어별로** 부트로더 로그와 디스어셈블에서 도출해 쓰고, 키트의 `mkemmc.py` 는 참조 예제(`examples/a136u-mt6833/`)로만 둔다.

## 4. 도출

| 대상 | 방법 | 자동화 |
|---|---|---|
| 파티션 이름 | 부트로더 로그의 `[GPT_LK][N]name=…`, LK 문자열, `partition not found` 로그 | 쉬움 |
| 파티션 크기·순서 | 펌웨어 이미지 크기, LP 메타데이터 (`super`) | 쉬움 |
| `boot_para` 위치 | LK 가 PIT 시작 블록을 300 MiB(`LBA 614400`)와 비교한다는 사실을 LK 디스어셈블에서 | **수작업** (키트가 이것을 놓쳐 부트모드 9 로 빠짐) |
| PIT 형식 (magic `0x12349876`, 대/소문자 이름) | 형식 역공학 | **수작업** |
| AVB 체인 파티션 (`prism`, `optics`) | vbmeta 서술자에서 체인 대상 이름과 공개키를 읽음 | 중 |
| super (sparse) | `simg2img` | 쉬움 |

## 5. 이미지 수정(I)과 위조(F)의 분리

`patch_emmc.py` 가 하는 세 가지 수정은 **모두 사용자 공간에 속한다.**

| 수정 | 이유 | 영향 단계 |
|---|---|---|
| `teegris_v4.rc` 의 `wait_for_prop … Ready` → `setprop … Ready`, `write /proc/iccc_ready 1` 주석 처리 | TEEGRIS 가 없어 `tzdaemon` 이 죽고 init 이 `on post-fs` 에서 대기 | second-stage init (F3 이후) |
| `fstab.emmc`, `fstab.mt6833` 의 userdata 줄 f2fs → ext4, `fileencryption`·`keydirectory` 제거 | 원래 줄은 TEE 가 만든 암호화 키를 요구 | userdata 마운트 |
| dm-verity FEC 무력화 (같은 stripe 의 미사용 블록 15개 반전) | FEC(RS(255,253))가 위 수정을 원복 | dm-verity |

설계 규칙:

| # | 규칙 |
|---|---|
| 1 | **F2 목표 실행은 `firmware` 바이트를 수정하지 않는다.** F2 의 `verify_ok`, `kernel_alive` 는 LK 와 커널 단계이고 위 수정은 그 뒤에 쓰인다 |
| 2 | 이 가설(F2 가 수정 없이 도달한다)은 **아직 시험하지 않았다.** `roadmap.md` 의 선행 실험 E1 이다 |
| 3 | F3 이상에서 수정이 필요하면 `kind: firmware` 를 `modified` 로 바꾸고 우회 장부에 I 로 기록한다 (부작용: "서명된 vendor 이미지 내용이 원본과 다름") |
| 4 | 수정 후에는 산출물을 원본과 **`cmp` 로 대조**한다. 키트에서 `/data` 의 APEX 를 원본과 비교하지 않아 쓰기 유실(#130)이 FEC 무력화에 가려졌다 |
| 5 | 수정 위치(블록 번호)는 빌드별이다. `patch_emmc.py` 는 사전 조건을 `assert` 해서 다른 빌드를 거부한다. 이 방식을 유지한다 |

## 6. 변경 경로 (게이트 문제)

6-5 `fixer-medium` 제안이 막힌 이유: `check_change.sh` 는 `06_machine/*.c|*.h` 만 스냅샷·diff 한다 (`:48, :61`). `build_lu.py`/`lu_manifest.json` 만 고친 회차는 "변경된 소스가 없습니다"로 반려된다 (`:107`). 적용 단계도 `build_lu.py` 를 다시 돌리지 않는다 (`pipeline.js:1641-1673`).

| 방안 | 내용 | 평가 |
|---|---|---|
| A | `check_change.sh` 의 감시 범위에 매체 파일을 넣고 적용 단계에서 매체를 재생성 | 게이트·파이프라인 수정 필요 |
| B | **매체 구조 변경을 loop 가 아니라 build 계층으로 취급**한다 (`CLAUDE.md` §9: "머신이 무엇을 전제로 생성됐는가"). `needs_layer_review` 가 서면 supervisor 가 매체를 재생성 | 기존 계층 개념에 맞는다. **권고** |

## 7. 호스트 인프라

| 항목 | 내용 |
|---|---|
| 이미지 | 9.2 GB. 머신이 `mmap(MAP_PRIVATE|MAP_NORESERVE)` 로 올리고 핸드오프 후 쓰기는 프로세스 안에서만 유지된다 |
| 쓰기 영속 | 진단 시에만 `REHOST_EMMC_WRITEBACK=1` + **사본 이미지** |
| 위치 | 큰 쓰기는 Linux 로컬 디스크에 둔다 (`CLAUDE.md` §15). Docker 에서는 볼륨 |
| 생성 시간 | 키트 기록 181~209초, 재현 실행 54초 (Docker 볼륨) |
| 디스크 | 작업 중 약 40 GB (AP 추출물 약 7 GB + super raw 6.7 GB + `emmc.img` 9.2 GB) |

## 8. 새 정지점

| 이름 | 증상 | 담당 |
|---|---|---|
| `partition_not_found` | LK 가 이름으로 조회한 파티션이 없음 (`partition not found`) | build 계층 (매체 재생성) |
| `download_mode_entry` | LK 가 Odin/다운로드 모드로 빠짐 (`sec_check_download: 7`). 원인 후보: `boot_para` 위치, oem digest 비교, 쓰기 상태 미정리 | 이미 `registry.yaml` 에 이름이 있다 (`fixer-bootflow`) |
| `sparse_super_gpt` | sparse super 를 GPT 로 오인 | 이미 있음 (`fixer-storage`) |

eMMC 컨트롤러(MSDC) 모델의 정지점은 [machine](machine.md) §5 에 있다.
