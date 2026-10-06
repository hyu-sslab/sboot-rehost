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

구현 메모: 순위 2 의 DTB 근거는 `mmc`/`msdc` 노드에 `bus-width` 만 있다고 eMMC 로 세지 않는다. **eMMC 표지**(`bus-width` 8, `non-removable` 또는 `no-sd`)가 있고 비활성이 아닐 때만 센다. 실제 LK DTB 의 `msdc1`(`bus-width` 4, `cd-gpios`, `mmc-hs200` 속성)은 SD 슬롯 후보라 아무 근거도 아니다. UFS 노드는 `status = okay` 가 명시되고 eMMC 표지 노드가 없을 때만 낮은 신뢰의 근거다 (실제 DTB 의 `ufshci` 에는 `status` 가 없어 아무것도 정하지 못했다). 순위 1 아래에 부트로더의 부트 장치 줄(`androidboot.boot_devices=…mmc|ufs`)을 중간 신뢰로 더했다. 모두 `scripts/detect_medium.py` 이고 못 정하면 `unknown` 이다.

키트는 `ufshci` 노드를 보고 UFS HCI 를 먼저 만들었다가 정지점이 바뀌지 않아 되돌렸다. 프로필의 `hci_kind: ufs` 고정(`mediatek.yaml:82` 근처)을 판정 규칙으로 바꾼다 ([stage-map](stage-map.md) §4).

## 3. 매니페스트 확장

`lu_manifest.json` 항목에 **출처 종류**를 추가한다.

| `kind` | 뜻 | 예 | 검증 참조 집합에 포함 |
|---|---|---|---|
| `firmware` | 펌웨어에서 온 바이트 | `boot`, `lk`, `preloader`, `super`, `vbmeta*`, `tee`, `dpm`, `param`, `up_param`, `efuse` | **예** |
| `zero` | 0 채움 | `misc`, `metadata`, `persistent`, `efs`, `seccfg`, `proinfo`, `nvram`, `frp` 등 LK 가 이름만 확인하는 파티션 | 아니오 |
| `synthesized` | 우리가 만든 구조 | GPT, PIT, `boot_para`, 포맷된 userdata(ext4) | **아니오** |
| `forged` | 위조 | `prism`/`optics` 의 AVB 체인 푸터 | **아니오** |
| `modified` | 펌웨어 바이트를 우리가 고쳤다 (§5 규칙 3) | F3 이상의 vendor 이미지 수정 | **예** (우회 장부에 종류 `I`, 검증 우회 보고의 신호) |

- 참조 집합에서 `synthesized`/`forged` 를 빼는 이유: 우리가 만든 바이트가 "펌웨어에 있는 문자열"의 근거가 되면 게이트 2 가 자기 자신을 확인한다. 합성 매체가 128 MB 미만이면 현행 `firmware_images()` 가 참조 집합에 넣는다 ([verification](verification.md) §4).
- 추가 필드: `lba`(고정 위치. `boot_para` 가 필요), `size`, `vendor`(예: `samsung` — PIT 는 Samsung 의 Odin 표다).
- Samsung 특정(PIT, `boot_para`, CSC 체인 `prism`/`optics`, `up_param`)은 **MT 일반이 아니다.** 프로필의 벤더 확장으로 분리한다. 키트 우회 분류에서 D(Samsung 특정) 14건이 이에 해당한다.
- **분담:** 플러그인은 매니페스트 기반 합성기(GPT, 0 채움, 펌웨어 바이트 배치)와 가이드([runbook](runbook.md) S5)를 제공한다. 벤더 구조(PIT, `boot_para`, 위조 체인)는 에이전트가 **펌웨어별로** 부트로더 로그와 디스어셈블에서 도출해 쓰고, 키트의 `mkemmc.py` 는 참조 예제(`examples/a136u-mt6833/`)로만 둔다.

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

## 9. 구현에서 정해진 것 (0.28.0)

파일은 `scripts/build_lu.py` · `scripts/detect_medium.py` 이고 현황은 [status](status.md) §10 의 P7 이다.

| 항목 | 구현 |
|---|---|
| 출력 이름 | 모든 매체에서 `fw/lu0.img` 를 유지한다. `run_full.sh` · 머신 템플릿 · `make_export.sh` 가 그 이름을 찾기 때문이다. "UFS 전용 이름 없음"은 Exynos 기본 이름(`keystorage` · `param` · `up_param`)을 eMMC 에서 빼고 결과에 `medium` 을 적는 것으로만 충족했다. 0.29.0 은 그 이름을 `--family exynos` 가 아닌 모든 계열에서도 뺀다 ([status](status.md) §10-3) |
| `--medium emmc` | 512 바이트 블록(다른 크기는 거부). 매니페스트가 없으면 위 기본 이름도 쓰지 않는다 |
| 매체 종류의 근거 | `medium` 키가 없거나 null 이거나 `unknown` 이고 `--medium` 도 주지 않았으면 결과에 `warning_medium` 이 실린다: 무엇이 종류를 정하는지(첫 부트로더 로그, `detect_medium.py`)를 한 문장으로 말한다. **UFS 기본값(4096 바이트 블록)은 이전 호환으로 남지만 조용하지 않다.** `--medium emmc\|ufs` 나 매니페스트의 `medium` 이 `emmc`·`ufs` 이면 경고가 없다 |
| 커맨드라인의 파티션 | `cmdline_plan.json` 의 UART 줄은 **계획이 이름 붙인 파티션**에만 쓴다. 순서: ① 계획의 `partition`(선택 `offset` 은 바이트, 기본 0) ② 계획의 `source`(그 글에서 "partition" 이라는 단어를 뺀 전체가 파티션 이름일 때만, 예 "PARAM partition". "boot image header" 는 아님) ③ 계획에 둘 다 없을 때 매니페스트의 `cmdline_partition` ④ 계획이 아무것도 말하지 않고 `param` 이라는 파티션이 있으면 거기에 쓰되(**`--family exynos` 일 때만.** 0.29.0 부터이고, 파이프라인이 항상 `--family` 를 넘긴다. 생략하면 예전 동작과 `warning_family`) 그 이름이 추측이라 `warning_cmdline_target`. **어느 것에도 해당하지 않으면 쓰지 않고 `warning_cmdline` 이 이유를 말한다** (파티션에서 오지 않는 커맨드라인, 매체에 없는 이름, 범위를 넘는 `offset`, `uart` 가 없는 계획). 기록은 `lu_provenance.json` 의 `injected` 에 파티션 이름 · 위치 · 근거(`plan.partition` · `plan.source` · `manifest.cmdline_partition` · `legacy_default`)로 남고 결과에 `cmdline_target` 이 실린다 |
| 항목 필드 | `kind`(없으면 `firmware`) · `lba`(고정 시작 블록, 뒤로 가면 겹침 오류) · `vendor`(라벨만) · `size`(작은 소스는 0 으로 채우고, 소스가 더 크면 오류 — 펌웨어 바이트는 자르지 않는다). `zero` 는 소스가 필요 없고 `size` 가 없으면 한 블록이며 그 사실을 알린다 |
| 출처 기록 | 이미지 옆 `lu_provenance.json`: 파티션 이름 → `kind`, 위치와 소스 바이트 수, 우리가 쓴 커맨드라인의 파티션 · 위치 · 근거. 같은 이름이 두 번이면 가장 덜 믿는 `kind` 가 이긴다. 같은 폴더에 두 매체를 만들면 마지막 것이 덮는다 |
| 벤더 구조 | PIT · `boot_para` · 위조 체인은 **만들지 않는다** (훅만 있다). 에이전트가 펌웨어별로 도출해 `synthesized` · `forged` 로 넘긴다. 키트의 `mkemmc.py` 는 재현하지 않았다 |
| 판정 | `detect_medium.py` 는 로그와 DTB 가 어긋나면(둘 다 초기화) 고르지 않고 `unknown`. QEMU 호스트 줄, 여러 종류를 한꺼번에 적은 줄, 실패·건너뜀 줄, Android `init:` 줄은 세지 않는다 |
| 연결 | 파이프라인이 Build 전에 DTB 로, 첫 회차 뒤 부트로더 로그로 `detect_medium.py` 를 돌려 `STATIC.md` 에 적고 `build_lu.py --medium` 에 넘긴다. `stage_map.json` 에는 `boot_medium` 블록을 쓰지 않는다 (매체 종류의 자리는 `lu_manifest.json` 의 `medium` 과 `lu_provenance.json`) |
| 열린 것 | eMMC 컨트롤러 골격 템플릿(`storage_hci.c.tmpl` 은 Exynos UFS 골격이라 eMMC 에는 제시하지 않고, 에이전트가 지식표와 방법만으로 MSDC 모델을 쓴다) ([status](status.md) §11) |
