#!/usr/bin/env bash
# tests/parts/canon.sh - 정본·스킬·릴리스 메타데이터: 버전 일치, CHANGELOG 항목, CLAUDE.md 의 새 서술,
# 스킬에서 6/6 REAL 제거, fixer-secureboot 의 하드웨어 해시 분기, docs/mediatek 링크, make_export.sh.
#
# check_release.sh 의 로직은 여기서 돌리지 않는다 (smoke.sh 가 가짜 저장소로 양방향 확인한다).
# 이 시험은 문서가 서로 어긋나지 않는지와, 정본에 넣기로 한 문장이 실제로 들어 있는지를 본다.
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"


cn_has() {   # cn_has <파일> <고정 문자열> -> yes|no
    if grep -qF -- "$2" "$1"; then echo yes; else echo no; fi
}

cn_main() {
    # smoke.sh 가 이 파일을 source 하므로 변수를 지역으로 둔다 (다른 절의 변수를 덮지 않는다)
    local CN PV MV FIRST DESC MDESC C28 CM EX ST SS FS FU RM CP O2 O5 EMD NDOC MISS WS K0 K1 K2 RUN1 R_NONE RC_NONE R_OK R_BAD RC_BAD R_SKIP H1 H2 sk f b n sc v
    CN="$ROOT/canon_t"; rm -rf "$CN"; mkdir -p "$CN"
    export PYTHONDONTWRITEBYTECODE=1

# =============================================================================
hdr "canon 1. 버전과 CHANGELOG"

PV=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "$REPO/.claude-plugin/plugin.json")
MV=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["plugins"][0]["version"])' "$REPO/.claude-plugin/marketplace.json")
chk "plugin.json 과 marketplace.json 의 버전이 같다" "$PV" "$MV"
chk "버전이 X.Y.Z 모양" "$(printf '%s' "$PV" | grep -cE '^[0-9]+\.[0-9]+\.[0-9]+$')" "1"
chk "CHANGELOG 에 현재 버전 머리말" "$(grep -cE "^## $(printf '%s' "$PV" | sed 's/\./\\./g') " "$REPO/CHANGELOG.md")" "1"
chk "CHANGELOG 에 0.28.0 머리말" "$(grep -c '^## 0\.28\.0 ' "$REPO/CHANGELOG.md")" "1"
# 0.28.0 절 안에 '확인하지 못한 것' 이 있어야 한다 (한 일만 적고 못 한 일을 빼지 않는다)
C28=$(awk '/^## 0\.28\.0 /{f=1;next} /^## /{f=0} f' "$REPO/CHANGELOG.md")
chk "CHANGELOG 0.28.0: 확인하지 못한 것 절" "$(printf '%s\n' "$C28" | grep -c '^### 확인하지 못한 것')" "1"
chk "CHANGELOG 0.28.0: 실제 QEMU 종단 실행을 주장하지 않는다" \
    "$(printf '%s\n' "$C28" | grep -c '종단 실행에 성공')" "0"
# 정본 §11 의 예외 도입은 규칙의 완화이고 사용자 결정 전이다. 완화를 '약화가 아니다' 라고 쓰지 않는다
chk "CHANGELOG 0.28.0: 예외 도입을 '약화한 것이 아니다' 라고 적지 않는다" \
    "$(printf '%s\n' "$C28" | grep -c '규칙을 약화한 것이 아니라')" "0"
chk "CHANGELOG 0.28.0: 예외 도입은 규칙의 완화라고 적는다" \
    "$(printf '%s\n' "$C28" | grep -c '이것은 규칙의 완화다')" "1"
chk "CHANGELOG 0.28.0: 사용자 결정 없이 들어갔다고 확인하지 못한 것에 적는다" \
    "$(printf '%s\n' "$C28" | grep -c '사용자의 결정 없이 들어갔다')" "1"
# 가장 최근 항목이 맨 위 (역순 정렬 유지)
FIRST=$(grep -m1 -E '^## [0-9]+\.[0-9]+\.[0-9]+ ' "$REPO/CHANGELOG.md" | awk '{print $2}')
chk "CHANGELOG 의 첫 항목이 현재 버전" "$FIRST" "$PV"

DESC=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["description"])' "$REPO/.claude-plugin/plugin.json")
MDESC=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["plugins"][0]["description"])' "$REPO/.claude-plugin/marketplace.json")
chk "plugin.json 설명에 6/6 이 없다"      "$(printf '%s' "$DESC" | grep -c '6/6')" "0"
chk "plugin.json 설명이 3-gate 를 말한다" "$(printf '%s' "$DESC" | grep -ci '3-gate\|three-gate\|3 gate')" "1"
chk "plugin.json 설명이 MediaTek 의 한계를 밝힌다" \
    "$(printf '%s' "$DESC" | grep -i 'mediatek' | grep -ci 'guide level')" "1"
chk "plugin.json 설명이 종단 실행 없음을 밝힌다" \
    "$(printf '%s' "$DESC" | grep -ci 'not yet run end to end')" "1"
chk "marketplace 설명이 MediaTek 을 과장하지 않는다" \
    "$(printf '%s' "$MDESC" | grep -ci 'Mobile SoCs (Exynos, MediaTek, ...)')" "0"
chk "marketplace 설명이 MediaTek 의 수준을 적는다" \
    "$(printf '%s' "$MDESC" | grep -ci 'guide level')" "1"

# =============================================================================
hdr "canon 2. CLAUDE.md 의 새 서술"

CM="$REPO/CLAUDE.md"
# 3절: 표면 선택, 칸 상태, kernel_alive 일반화, 채널, 계열
chk "§3 표면 칸은 선택"                       "$(cn_has "$CM" '**표면 칸은 선택이다.**')" "yes"
chk "§3 칸 상태 셋"                           "$(cn_has "$CM" '`reached_bypassed`')" "yes"
chk "§3 도달 서술 'F2 (verify_ok 우회 N건)'"  "$(cn_has "$CM" 'F2 (verify_ok 우회 N건)')" "yes"
chk "§3 kernel_alive 는 어느 채널에서든"     "$(cn_has "$CM" '커널만 낼 수 있는 줄이 어느 관측 채널에서든')" "yes"
chk "§3 대체 토큰이면 '배너 미관측' 기록"     "$(cn_has "$CM" '배너 미관측')" "yes"
chk "§3 토큰 파일의 채널 열"                  "$(cn_has "$CM" '<칸><TAB><토큰>[<TAB><채널>]')" "yes"
chk "§3 관측 채널 표 (memdump)"               "$(cn_has "$CM" '| `memdump` |')" "yes"
chk "§3 memdump_plan.json"                    "$(cn_has "$CM" 'memdump_plan.json')" "yes"
chk "§3 계열은 start 가 판별"                 "$(cn_has "$CM" '`start` 가 펌웨어를 받은 시점에')" "yes"
chk "§3 family_kit.py 와 프롬프트 줄"         "$(cn_has "$CM" 'Family knowledge:')" "yes"
chk "§3 계열 자료에 값이 없다"                "$(cn_has "$CM" '계열 자료에는 값')" "yes"
chk "§3 MediaTek 은 한 대에서 도출한 후보"    "$(cn_has "$CM" '**SM-A136U 한 대**')" "yes"
chk "§3 입력 대기가 관측될 때만 NO_INPUT_PATH" "$(cn_has "$CM" '회차가 입력을 기다리며 멈춘 것이 관측됐는데 입력 경로가 없을 때만')" "yes"
# 4절: KNOWN_FIXERS, 새 스크립트
chk "§4 KNOWN_FIXERS 하드코딩을 적는다"      "$(cn_has "$CM" 'KNOWN_FIXERS')" "yes"
chk "§4 '새 fixer 는 파일 하나' 서술을 정정"   "$(cn_has "$CM" '**새 fixer 는 파일 하나와 등록 몇 줄이 아니다.**')" "yes"
chk "§4 옛 서술이 남아 있지 않다"             "$(cn_has "$CM" '새 fixer 는 파일 하나와 등록 몇 줄이다.')" "no"
chk "§4 프로필의 knowledge:/runbook: 키"      "$(cn_has "$CM" '`knowledge:` · `runbook:`')" "yes"
for sc in clean_env.sh qemu_tree.sh family_kit.py detect_medium.py memdump_observe.py verify_gates.py verify_prep.py make_negative_image.py env_manifest.json; do
    chk "§4 스크립트 표에 $sc" "$(cn_has "$CM" "\`$sc\`")" "yes"
done
# 7절: 우회 기록
chk "§7 부작용 비움 금지"                     "$(cn_has "$CM" '`(기록 없음)` 이면 무효')" "yes"
chk "§7 메타 한 줄"                           "$(cn_has "$CM" '- 메타: 종류=P; 표지=F,L; 출처=A; 도출=semi')" "yes"
chk "§7 패치 표 행 태그"                      "$(cn_has "$CM" '/* bypass:<id> */')" "yes"
for v in '`M` 모델' '`I` 이미지 수정' '`X` 근거 부족'; do
    chk "§7 메타 어휘 $v" "$(cn_has "$CM" "$v")" "yes"
done
chk "§7 호스트 진단은 게스트 증거가 아니다"   "$(cn_has "$CM" '머신의 호스트 진단')" "yes"
# 8절: 커널 채널
chk "§8 정체는 채널별로"                      "$(cn_has "$CM" '**정체는 채널별로 계산한다.**')" "yes"
# 10절: 정지 조건
chk "§10 BLOCKED_ARCH 의 새 의미"             "$(cn_has "$CM" '진입 시그니처(GFH 진입 · 페이로드 선두 벡터 테이블 · crt0)를 찾지 못함')" "yes"
chk "§10 옛 BLOCKED_ARCH 서술이 없다"         "$(cn_has "$CM" '해당 아키텍처의 진입 스텁 시그니처 미정의')" "no"
chk "§10 arm32 라는 이유로 정지하지 않는다"   "$(cn_has "$CM" 'arm32 라는 이유로 정지하지 않는다')" "yes"
chk "§10 BLOCKED_NO_INPUT_PATH 는 관측 기반"  "$(cn_has "$CM" '회차가 입력을 기다리며 멈췄는데')" "yes"
chk "§10 환경 매니페스트 불일치"              "$(cn_has "$CM" '환경 매니페스트 불일치')" "yes"
chk "§10 check_env 의 skipped 예외를 밝힌다"  "$(cn_has "$CM" '`skipped`')" "yes"
chk "§10 MAX_EXCEPTIONS 는 기본 꺼짐"        "$(cn_has "$CM" '`MAX_EXCEPTIONS`')" "yes"
# 11절: 검증
chk "§11 게스트 콘솔 = UART + 메모리 덤프"    "$(cn_has "$CM" '**검증이 읽는 게스트 콘솔 = UART 콘솔')" "yes"
chk "§11 게이트 1 은 빌드된 소스만"           "$(cn_has "$CM" '**실제로 빌드된** 머신 소스')" "yes"
chk "§11 게이트 3 은 pmemsave 외 모니터 명령" "$(cn_has "$CM" '`pmemsave` 외의 모니터 명령')" "yes"
chk "§11 검증 우회 보고 절"                   "$(cn_has "$CM" '### 검증 우회 보고')" "yes"
chk "§11 판정 문구"                           "$(cn_has "$CM" 'VERIFIED (출처 검증 통과) · 검증 우회 N건 · verify_ok: reached_bypassed')" "yes"
chk "§11 하드웨어 해시 예외 절"               "$(cn_has "$CM" '### 유일한 예외')" "yes"
chk "§11 예외는 소프트웨어 해시에 적용 안 함" "$(cn_has "$CM" '소프트웨어 해시 펌웨어는 그대로 무패치로')" "yes"
chk "§11 엔진 모델링 먼저 (a)"                "$(cn_has "$CM" '**엔진을 모델링(M)**')" "yes"
chk "§11 우리가 만든 바이트는 참조에서 제외"  "$(cn_has "$CM" '우리가 만든 바이트는 근거가 되지 않는다')" "yes"
# 14, 15절
chk "§14 init 인자"                           "$(cn_has "$CM" '/sboot-rehost:init [--clean] [--wipe-workspaces] [--replace-unmarked]')" "yes"
chk "§14 판정은 env_revision"                 "$(cn_has "$CM" '`env_manifest.json` 의 `env_revision`')" "yes"
chk "§14 --wipe-workspaces 는 이동"           "$(cn_has "$CM" '삭제가 아니라 `_archive/<id>_<시각>` 으로 이동')" "yes"
chk "§14 표지 없는 것은 지우지 않는다"        "$(cn_has "$CM" '지우는 것은 이 플러그인이 만들었다는 표지가 있는 것뿐이다')" "yes"
chk "§14 .sboot_version"                      "$(cn_has "$CM" '.sboot_version')" "yes"
chk "§15 도해의 6항목 표기가 없다"            "$(cn_has "$CM" '6항목 측정')" "no"
chk "§15 verdict_script.json 설명"            "$(cn_has "$CM" '게이트 3항 + 참고 지표 + 검증 우회 보고 측정')" "yes"
chk "§15 lu_provenance.json"                  "$(cn_has "$CM" 'lu_provenance.json')" "yes"
chk "CLAUDE.md 에 6/6 이 없다"                "$(cn_has "$CM" '6/6')" "no"
# 정직성 규칙 7개 표는 그대로 (규칙을 약화시키지 않았다)
chk "§7 규칙 7개가 남아 있다" "$(awk '/^## 7\./{f=1;next} /^## 8\./{f=0} f' "$CM" | grep -cE '^\| [1-7] \| \*\*')" "7"
chk "§7 적응형 토글 금지가 '완화해도 지키는 것' 에 남아 있다" "$(cn_has "$CM" '| **추측 스텁 금지** | 특히 적응형 토글.')" "yes"

# §11 의 예외는 규칙의 완화이고 사용자가 아직 결정하지 않았다 (리뷰 지적: 완화를 완화가 아니라고 적었고,
# 조건은 프롬프트뿐이었다). 정본이 그 사실과 조건, 조건의 집행 수단을 정직하게 적는지 본다.
chk "§11 예외 표 행이 사용자 미승인을 밝힌다"   "$(cn_has "$CM" '사용자가 아직 승인하지 않은 잠정 예외다')" "yes"
chk "§11 예외 절의 제목이 잠정이라고 적는다"    "$(grep -c '^### 유일한 예외 .*(잠정)$' "$CM")" "1"
chk "§11 완화이고 사용자 결정을 받지 않았다"    "$(cn_has "$CM" '이 예외는 규칙을 완화한 것이고, 사용자의 결정을 받지 않았다')" "yes"
chk "§11 되돌리는 법: 절을 지우면 원래 규칙"     "$(cn_has "$CM" '규칙은 예외 없이 원래대로 돌아간다')" "yes"
chk "§11 (b) 는 선행 조건이 갖춰졌을 때만"      "$(cn_has "$CM" '아래 선행 조건이 갖춰졌을 때만')" "yes"
chk "§11 선행 조건: STATIC.md 의 hash_engine 행"  "$(cn_has "$CM" '첫 칸이 `hash_engine`, 둘째 칸이 `hardware` 인 행')" "yes"
chk "§11 선행 조건: fixer 는 그 행을 쓰지 못한다" "$(cn_has "$CM" '**fixer 는 이 행을 쓰지 못한다**')" "yes"
chk "§11 (a) 불가는 기계가 판정하지 못한다고 적는다" "$(cn_has "$CM" '기계는 (a) 의 실현 불가를 판정하지 못한다')" "yes"
chk "§11 선행 조건은 필요 조건이지 충분 조건이 아니다" "$(cn_has "$CM" '필요 조건이지 충분 조건이 아니다')" "yes"
# 정본이 '기계가 확인한다'고 말하는 것은 코드가 실제로 확인할 때만이다. 코드에 hash_engine 검사가 생기면
# 이 문장도 고쳐야 한다 (아니면 구현된 검사를 미구현이라 적는 것이다). 아직 없으면 미구현이라고 적어야 한다.
CODE_HAS=no
grep -qs 'hash_engine' "$S/verify_gates.py" "$S/check_change.sh" && CODE_HAS=yes
[ "$CODE_HAS" = "yes" ] && EXPECT_UNIMPL=no || EXPECT_UNIMPL=yes
chk "§11 선행 조건의 기계 검사: 코드에 있으면 '미구현' 이 아니고, 없으면 '미구현' 이다" \
    "$(cn_has "$CM" '**미구현.** 설계는 `check_change.sh` 가')" "$EXPECT_UNIMPL"

# =============================================================================
hdr "canon 3. 스킬: 6/6 REAL 제거, 새 완료 조건"

for sk in start export status init; do
    f="$REPO/skills/$sk/SKILL.md"
    chk "skills/$sk: 6/6 이 없다"  "$(cn_has "$f" '6/6')" "no"
    chk "skills/$sk: FORCED 표기가 없다" "$(cn_has "$f" 'FORCED')" "no"
    chk "skills/$sk: frontmatter name" "$(sed -n '2p' "$f")" "name: $sk"
done
EX="$REPO/skills/export/SKILL.md"
chk "export: 게이트 3/3 + 마일스톤 + 검증 우회 표기" "$(cn_has "$EX" '**게이트 3/3 통과.**')" "yes"
chk "export: 목표 마일스톤 도달"             "$(cn_has "$EX" '**목표 마일스톤 도달.**')" "yes"
chk "export: 검증 우회 건수 명시"            "$(cn_has "$EX" '**검증 우회 건수를 명시.**')" "yes"
chk "export: F2 의 최종 칸은 kernel_alive"   "$(cn_has "$EX" '**F2**=`kernel_alive`')" "yes"
chk "export: 검증 우회가 있어도 막지 않고 병기" "$(cn_has "$EX" '0 보다 커도 export 는 막지 않는다')" "yes"
chk "export: BUNDLE_FIRMWARE"                "$(cn_has "$EX" 'BUNDLE_FIRMWARE=0')" "yes"
chk "export: run.sh 가 합성 매체를 넘긴다"   "$(cn_has "$EX" '`run.sh` 는 합성 매체를 넘긴다')" "yes"
chk "export: run.sh 는 회차가 돈 조건으로 돈다" "$(cn_has "$EX" '**`run.sh` 는 회차가 돈 조건으로 돈다.**')" "yes"
chk "export: -accel tcg,thread=single (handoff_tick)" "$(cn_has "$EX" '`-accel tcg,thread=single`')" "yes"
chk "export: RUN_TIMEOUT_S 를 안내한다"      "$(cn_has "$EX" 'RUN_TIMEOUT_S')" "yes"
chk "export: -cpu 를 기본으로 주지 않는다"   "$(cn_has "$EX" '`-cpu` 는 주지 않는다.')" "yes"
chk "export: 호출 예가 CPU 를 고정으로 넘기지 않는다" "$(grep -c '^MACHINE=.* CPU=' "$EX")" "0"
ST="$REPO/skills/status/SKILL.md"
chk "status: 검증 열이 VERIFIED/UNVERIFIED"  "$(cn_has "$ST" '`VERIFIED`(게이트 3/3)')" "yes"
chk "status: 검증 우회 건수 병기"            "$(cn_has "$ST" '검증 우회 건수')" "yes"
SS="$REPO/skills/start/SKILL.md"
chk "start: .sboot_version 을 새 워크스페이스에만" "$(cn_has "$SS" '**새로 만든 워크스페이스에만** 루트에 `.sboot_version`')" "yes"
chk "start: 재개 때는 덮어쓰지 않는다"       "$(cn_has "$SS" '쓰지도 덮어쓰지도 않는다')" "yes"
chk "start: 계열 판별 근거를 INPUT.md·STATIC.md 에" "$(cn_has "$SS" 'soc_family_evidence')" "yes"
chk "start: family_kit.py"                   "$(cn_has "$SS" 'family_kit.py')" "yes"
chk "start: 옛 BLOCKED_ARCH 서술이 없다"     "$(cn_has "$SS" '현재 arm32')" "no"
chk "start: 검증 우회 병기 문구"             "$(cn_has "$SS" 'verify_ok: reached_bypassed')" "yes"
# arch 는 입력이 아니라 도출값이다. 규칙 없이 파이프라인에 넘기면 기본값(arm64)이 AArch32 이미지를 오류 없이
# AArch64 exec 스테이지로 읽는다 (리뷰 지적).
PA=$(awk '/^pipeline\.js\(\{/{f=1} f{print} f && /^\}\)/{exit}' "$SS")
chk "start: pipeline 인자 블록을 찾았다"            "$(printf '%s\n' "$PA" | grep -c 'bootloader_path')" "1"
chk "start: pipeline 인자 목록에 arch 가 없다"       "$(printf '%s\n' "$PA" | grep -cw 'arch')" "0"
chk "start: arch 는 넘기지 않는다고 적는다"          "$(cn_has "$SS" '**`arch` 는 넘기지 않는다.**')" "yes"
chk "start: arch 는 입력이 아니라 도출값"            "$(cn_has "$SS" '아키텍처는 입력이 아니라 **도출값**이다')" "yes"
chk "start: 두 해석으로 읽고 시그니처가 확인되는 쪽" "$(cn_has "$SS" '두 해석으로 읽고')" "yes"
chk "start: 기본값(arm64)으로 대신하지 않는다"       "$(cn_has "$SS" '기본값(arm64)으로 대신하지 않는다')" "yes"
chk "start: 덮어쓸 때는 decision 에 남긴다"          "$(cn_has "$SS" "'arm64'|'arm32'\` 를 명시하고, 그 사실과 이유를 \`journal.sh decision\` 에 남긴다")" "yes"
chk "start: 하드웨어 해시 예외는 잠정"               "$(cn_has "$SS" '사용자가 아직 승인하지 않은 잠정 예외다')" "yes"
# smoke.sh 가 걸어 둔 조건 (start 에 '리셋 PC', pipeline.js 를 언급하는 스킬은 하나)
chk "start: 실행 범위('리셋 PC')가 남아 있다" "$(cn_has "$SS" '리셋 PC')" "yes"
chk "pipeline.js 를 부르는 스킬은 하나"       "$(grep -l 'pipeline.js' "$REPO"/skills/*/SKILL.md | wc -l | tr -d ' ')" "1"

# =============================================================================
hdr "canon 4. fixer-secureboot 와 지식표: 하드웨어 해시 분기"

FS="$REPO/agents/fixer-secureboot.md"
chk "fixer-secureboot: 해시 계산 위치를 먼저 도출"   "$(cn_has "$FS" '**First decide where the digest is computed.**')" "yes"
chk "fixer-secureboot: 소프트웨어 해시는 무패치 통과" "$(cn_has "$FS" 'Software hash - the premise that holds')" "yes"
chk "fixer-secureboot: 하드웨어 해시 절"              "$(cn_has "$FS" 'Hardware hash - the premise that does not hold')" "yes"
chk "fixer-secureboot: (a) 엔진 모델링"               "$(cn_has "$FS" '(a) Model the engine (kind M)')" "yes"
chk "fixer-secureboot: (b) 라벨 달린 우회"            "$(cn_has "$FS" '(b) Labelled bypass')" "yes"
chk "fixer-secureboot: (c) 정지"                      "$(cn_has "$FS" '(c) Stop')" "yes"
chk "fixer-secureboot: 라벨 규칙을 풀지 않는다"       "$(cn_has "$FS" 'loosen the labelling rule')" "yes"
chk "fixer-secureboot: 부작용 비움 금지"              "$(cn_has "$FS" 'never `(기록 없음)`')" "yes"
chk "fixer-secureboot: 패치 표 행 태그"               "$(cn_has "$FS" '/* bypass:<id> */')" "yes"
chk "fixer-secureboot: 음성 시험은 건드리지 않는다"   "$(cn_has "$FS" 'the negative test stays possible')" "yes"
chk "fixer-secureboot: 머신이 성공 문자열을 내는 것은 계속 금지" "$(cn_has "$FS" 'the machine printing a success string')" "yes"
chk "fixer-secureboot: 계열 자료 줄을 읽는다"         "$(cn_has "$FS" 'Family knowledge:')" "yes"
chk "fixer-secureboot: 소프트웨어 해시의 무패치 전제는 그대로 남아 있다" "$(cn_has "$FS" 'So verification is supposed to pass')" "yes"
chk "fixer-secureboot: 하드웨어 해시 선언은 fixer 의 몫이 아니다" "$(cn_has "$FS" 'You do not get to declare it a hardware hash.')" "yes"
chk "fixer-secureboot: STATIC.md 의 hash_engine 행을 먼저 읽는다" "$(cn_has "$FS" '**Read STATIC.md first.**')" "yes"
chk "fixer-secureboot: 행이 없으면 소프트웨어 해시로 다룬다" "$(cn_has "$FS" 'treat the firmware as a software')" "yes"
chk "fixer-secureboot: 행을 스스로 쓰지 않는다"       "$(cn_has "$FS" 'do not write the row yourself')" "yes"
chk "fixer-secureboot: (b) 는 hash_engine 행이 있을 때만" "$(cn_has "$FS" 'Only if (a) is not feasible and the `hash_engine` row exists.')" "yes"
chk "fixer-secureboot: 예외가 잠정이라고 적는다"      "$(cn_has "$FS" 'also **provisional**')" "yes"
chk "fixer-secureboot: 금지 변경의 예외도 hash_engine 행이 조건" "$(cn_has "$FS" 'For a hardware-hash firmware (the `hash_engine` row exists)')" "yes"
FU="$REPO/knowledge/faults_unified.md"
chk "faults_unified: avb_verify_fail 행에 분기"       "$(grep '^| `avb_verify_fail`' "$FU" | grep -c 'Hardware engine')" "1"
chk "faults_unified: 함정 목록에도 분기"              "$(cn_has "$FU" 'Do not patch out `avb_verify_fail` when the hash is software.')" "yes"
chk "faults_unified: 라벨 없는 우회를 허용하지 않는다" "$(cn_has "$FU" 'labelled bypass')" "yes"

# =============================================================================
hdr "canon 5. 문서 정합성"

# README: 시험 수 자리표시자가 남지 않았고, 문서 표에 docs/mediatek 가 있다
RM="$REPO/README.md"
chk "README: 자리표시자가 남지 않았다"       "$(cn_has "$RM" '__PARTS_COUNT__')" "no"
chk "README: docs/mediatek 가 문서 표에"      "$(cn_has "$RM" 'docs/mediatek/README.md')" "yes"
chk "README: MediaTek 은 가이드 수준이라고 적는다" "$(cn_has "$RM" '**가이드 수준.**')" "yes"
chk "README: 플러그인이 끝까지 진행한 적은 없다고 적는다" "$(cn_has "$RM" '플러그인이 자동으로 이 계열의 기기를 끝까지 진행한 적은 없다')" "yes"
chk "README: 실제 QEMU 실행 없음을 유지"      "$(cn_has "$RM" '| 실제 QEMU 실행 | **없음**')" "yes"
chk "README: 하드웨어 해시 예외는 잠정이다"   "$(cn_has "$RM" '사용자가 아직 승인하지 않은 잠정 예외')" "yes"
chk "README: 옛 196개 표기가 없다"            "$(cn_has "$RM" '시험 196개')" "no"
chk "README: BLOCKED_ARCH 의 옛 설명이 없다"  "$(cn_has "$RM" '진입 스텁 시그니처 미정의')" "no"
# components.md
CP="$REPO/docs/components.md"
chk "components: 폐기된 6항목 표가 없다"      "$(cn_has "$CP" '| 5 | 스토리지 이중 구동 |')" "no"
chk "components: 검증 표가 게이트 1~3 과 참고 4~7" "$(grep -cE '^\| [1-3] \| \*\*게이트\*\*|^\| [4-7] \| 참고' "$CP")" "7"
for sc in clean_env.sh qemu_tree.sh family_kit.py detect_medium.py memdump_observe.py verify_gates.py verify_prep.py make_negative_image.py env_manifest.json faults_mediatek.md runbook_mediatek.md machine_mixed_arch.c.tmpl; do
    chk "components: $sc" "$(cn_has "$CP" "$sc")" "yes"
done
chk "components: 새 fixer 서술 정정"          "$(cn_has "$CP" '**새 fixer 는 파일 하나와 등록 몇 줄이 아니다.**')" "yes"
# onboarding: 정지 코드 표, 05 의 버전 하드코딩 제거
O2="$REPO/docs/onboarding/02-unified-chain.md"
chk "onboarding 02: BLOCKED_KO"               "$(cn_has "$O2" '`BLOCKED_KO`')" "yes"
chk "onboarding 02: BLOCKED_BUILD"            "$(cn_has "$O2" '`BLOCKED_BUILD`')" "yes"
chk "onboarding 02: 옛 BLOCKED_ARCH 서술이 없다" "$(cn_has "$O2" '진입 스텁 시그니처 미정의')" "no"
O5="$REPO/docs/onboarding/05-plugin-check.md"
chk "onboarding 05: 버전이 하드코딩되어 있지 않다" "$(grep -cE '`[0-9]+\.[0-9]+\.[0-9]+`|V=[0-9]+\.[0-9]+\.[0-9]+' "$O5")" "0"
# 엠대시 없음 (0.25.2 에서 정한 문체 규칙)
EMD=0
for f in "$RM" "$CP" "$REPO"/docs/onboarding/*.md; do
    n=$(grep -c '—' "$f"); EMD=$((EMD + n))
done
chk "README · components · onboarding 에 엠대시 없음" "$EMD" "0"

# docs/mediatek: 링크가 풀리고, README 의 문서 수가 실제와 같다
cat > "$CN/links.py" <<'PY'
import os, re, sys
repo = sys.argv[1]
bad = []
def check(path):
    base = os.path.dirname(path)
    text = open(path, encoding="utf-8").read()
    text = re.sub(r"```.*?```", "", text, flags=re.S)       # 코드 블록 안의 괄호는 링크가 아니다
    text = re.sub(r"`[^`\n]*`", "", text)                     # 인라인 코드도
    for m in re.finditer(r"\[[^\]\n]*\]\(([^)\s]+)\)", text):
        t = m.group(1)
        if re.match(r"^[a-z]+://", t) or t.startswith("mailto:") or t.startswith("#"):
            continue
        f = t.split("#", 1)[0]
        if not f:
            continue
        if not os.path.exists(os.path.normpath(os.path.join(base, f))):
            bad.append("%s -> %s" % (os.path.relpath(path, repo), t))
for d in ("docs/mediatek",):
    for n in sorted(os.listdir(os.path.join(repo, d))):
        if n.endswith(".md"):
            check(os.path.join(repo, d, n))
for f in ("README.md", "docs/components.md", "docs/onboarding/README.md"):
    check(os.path.join(repo, f))
print("OK" if not bad else "BAD " + "; ".join(bad))
PY
chk "docs/mediatek · README · components 의 링크가 풀린다" "$(python3 "$CN/links.py" "$REPO")" "OK"

NDOC=$(ls "$REPO"/docs/mediatek/*.md | wc -l | tr -d ' ')
chk "docs/mediatek/README 의 '문서 목록 (N개)' 가 실제와 같다" \
    "$(grep -c "^## 4\. 문서 목록 (${NDOC}개)" "$REPO/docs/mediatek/README.md")" "1"
# README 의 문서 표가 폴더의 모든 문서를 가리킨다
MISS=""
for f in "$REPO"/docs/mediatek/*.md; do
    b=$(basename "$f" .md)
    [ "$b" = "README" ] && continue
    grep -q "\[$b\]($b.md)" "$REPO/docs/mediatek/README.md" || MISS="$MISS $b"
done
chk "docs/mediatek/README 가 모든 문서를 가리킨다" "${MISS:- }" " "

# status.md 가 '구현됨' 으로 적은 파일이 실제로 있다 (경로 접두가 있는 것만, examples/ 와 tests/ 는 제외)
cat > "$CN/paths.py" <<'PY'
import os, re, sys
repo = sys.argv[1]
text = open(os.path.join(repo, "docs/mediatek/status.md"), encoding="utf-8").read()
# 구현 현황(§10)과 미결(§11)만: 옛 v0.27.0 줄 번호 인용은 ':' 때문에 걸리지 않는다
sec = re.search(r"^## 10\. 구현 현황.*", text, re.S | re.M)
if not sec:
    print("NO_SECTION"); sys.exit(0)
bad = []
for m in re.finditer(r"`((?:scripts|knowledge|templates|agents|profiles|skills|fixers|workflows|docs)/[A-Za-z0-9_./-]+)`", sec.group(0)):
    p = m.group(1)
    if "*" in p or p.endswith("/"):
        continue
    if p in ("docs/agent-architecture-rationale.md", "docs/improvement-proposals.md"):
        continue            # 추적되지 않는 문서 (status 가 그렇다고 적는다)
    if not os.path.exists(os.path.join(repo, p)):
        bad.append(p)
print("OK" if not bad else "MISSING " + ", ".join(sorted(set(bad))))
PY
chk "status.md §10·§11 이 적은 파일이 실제로 있다" "$(python3 "$CN/paths.py" "$REPO")" "OK"

# Q3 은 사용자가 답하지 않았다. 문서가 그것을 감추지 않는다 (D2), 미구현 조건을 열린 항목으로 둔다 (D6)
chk "status.md D2 가 사용자 답이 없다고 적는다" "$(grep '^| D2 |' "$REPO/docs/mediatek/status.md" | grep -c '사용자가 명시적으로 답한 기록이 없다')" "1"
chk "status.md D6: 하드웨어 해시 예외의 선행 조건은 기계가 확인하지 않는다" "$(grep -c '^| D6 |' "$REPO/docs/mediatek/status.md")" "1"
chk "roadmap Q3 행이 잠정이라고 적는다" "$(grep '^| Q3 |' "$REPO/docs/mediatek/roadmap.md" | grep -c '잠정')" "1"
# 문서 사이의 단일 출처: 구현 현황 표는 status.md 에만 있다 (다른 설계 문서는 status 를 가리킨다)
chk "roadmap 이 status 를 가리킨다"           "$(cn_has "$REPO/docs/mediatek/roadmap.md" '[status](status.md)')" "yes"
chk "status.md 에 '구현 현황' 절이 있다"       "$(grep -c '^## 10\. 구현 현황' "$REPO/docs/mediatek/status.md")" "1"
chk "status.md 에 '미결' 절이 있다"           "$(grep -c '^## 11\. 미결' "$REPO/docs/mediatek/status.md")" "1"
chk "status.md 가 정본의 배선 의존을 밝힌다"   "$(cn_has "$REPO/docs/mediatek/status.md" '정본(`CLAUDE.md`)이 규칙으로 서술하는 동작')" "yes"
chk "status.md 의 시험 수 자리표시자가 남지 않았다" "$(cn_has "$REPO/docs/mediatek/status.md" '__CANON_COUNT__')" "no"

# =============================================================================
hdr "canon 6. make_export.sh: 매체 전달, 펌웨어 없는 키트, 계열 패치 세트"

bash -n "$S/make_export.sh"
chk "make_export.sh 문법" "$?" "0"
/bin/bash -n "$S/make_export.sh" 2>/dev/null
chk "make_export.sh 문법 (시스템 bash)" "$?" "0"

WS="$CN/ws"; mkdir -p "$WS"/{03_bootloader,06_machine,07_logs,fw,02_unpacked}
printf 'CONTAINER-BYTES' > "$WS/03_bootloader/preloader.img"
printf 'MEDIUM-BYTES'    > "$WS/fw/lu0.img"
printf '{"partitions":[]}' > "$WS/lu_manifest.json"
printf '{"partitions":{}}' > "$WS/fw/lu_provenance.json"
printf '### 우회 #1\n- 대상: a\n' > "$WS/06_machine/bypasses.md"
printf 'int x;\n' > "$WS/06_machine/machine_full.c"
printf 'kernel_entry\tjump to K64\n' > "$WS/milestone_tokens.txt"
printf '{}' > "$WS/stage_map.json"
printf '{"channel":"memdump","region_base":"0x50100000","region_size":16384,"console_size":4096,"source":"cmdline","evidence":"synthetic"}' > "$WS/memdump_plan.json"
printf '1.0 [   0.000000] Linux version synthetic\n' > "$WS/07_logs/kernel_1.log"
printf 'host line\n' > "$WS/07_logs/host_1.txt"
cat > "$CN/fakeq" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = "--version" ]; then echo "fake qemu"; exit 0; fi
echo "FAKEQ ARGS: $*"
EOF
chmod +x "$CN/fakeq"

K1="$CN/kit_bundled"
WS="$WS" DEST="$K1" QEMU="$CN/fakeq" MACHINE=mt_synth SURFACE=none FAMILY=mediatek \
    bash "$S/make_export.sh" >"$CN/mk1.log" 2>&1
chk "묶음 키트: 종료코드 0" "$?" "0"
chk "묶음 키트: 컨테이너 이름을 따른다 (preloader.img)" "$([ -f "$K1/firmware/preloader.img" ] && echo yes || echo no)" "yes"
chk "묶음 키트: 합성 매체를 넣는다"        "$([ -f "$K1/firmware/lu0.img" ] && echo yes || echo no)" "yes"
bash -n "$K1/run.sh"
chk "묶음 키트: run.sh 문법"               "$?" "0"
chk "묶음 키트: run.sh 가 -drive 로 매체를 넘긴다" "$(cn_has "$K1/run.sh" 'id=lu0,snapshot=on')" "yes"
chk "묶음 키트: run.sh 가 컨테이너를 -kernel 로" "$(cn_has "$K1/run.sh" 'firmware/preloader.img')" "yes"
chk "묶음 키트: SURFACE=none 이면 명령을 치지 않는다" "$(cn_has "$K1/run.sh" '--surface none')" "yes"
chk "묶음 키트: --cmd 가 없다"             "$(cn_has "$K1/run.sh" '--cmd ')" "no"
chk "묶음 키트: -m 을 넘긴다 (회차와 같은 2G)" "$(cn_has "$K1/run.sh" '-m 2G')" "yes"
chk "묶음 키트: build.sh 가 mediatek 세트를 적용" "$(cn_has "$K1/scripts/build.sh" '--family mediatek')" "yes"
chk "묶음 키트: build.sh 에 표식이 남지 않았다" "$(cn_has "$K1/scripts/build.sh" '__PATCH_FAMILY__')" "no"
bash -n "$K1/scripts/build.sh"
chk "묶음 키트: build.sh 문법"             "$?" "0"
chk "묶음 키트: patch_qemu_core.py 를 키트에 넣는다" "$([ -f "$K1/scripts/patch_qemu_core.py" ] && echo yes || echo no)" "yes"
chk "묶음 키트: memdump 관측기를 넣는다"   "$([ -f "$K1/scripts/memdump_observe.py" ] && [ -f "$K1/scripts/memdump_plan.json" ] && echo yes || echo no)" "yes"
chk "묶음 키트: run.sh 가 관측기를 돌린다" "$(cn_has "$K1/run.sh" 'memdump_observe.py')" "yes"
chk "묶음 키트: 커널 로그를 evidence 에"   "$([ -f "$K1/evidence/kernel_1.log" ] && echo yes || echo no)" "yes"
chk "묶음 키트: 호스트 줄도 evidence 에 (증거 아님으로 표기됨)" "$([ -f "$K1/evidence/host_1.txt" ] && echo yes || echo no)" "yes"
chk "묶음 키트: lu_provenance.json 을 루트에" "$([ -f "$K1/lu_provenance.json" ] && echo yes || echo no)" "yes"
chk "묶음 키트: SHA256SUMS 를 만들지 않는다 (이전 동작)" "$([ -f "$K1/firmware/SHA256SUMS" ] && echo yes || echo no)" "no"
# 가짜 QEMU 로 run.sh 를 실제로 돌려 인자를 본다
RUN1=$(cd "$K1" && perl -e 'alarm 60; exec @ARGV' bash run.sh 2>&1)
chk "묶음 키트: 실행하면 QEMU 에 -drive 가 간다" "$(printf '%s' "$RUN1" | grep -c 'FAKEQ ARGS:.*-drive file=.*firmware/lu0.img,if=none,format=raw,id=lu0,snapshot=on')" "1"
chk "묶음 키트: 실행하면 -monitor unix 가 간다 (관측기)" "$(printf '%s' "$RUN1" | grep -c 'FAKEQ ARGS:.*-monitor unix:')" "1"

# 계열을 주지 않으면 이전 동작 (exynos 세트)
K0="$CN/kit_default"
WS="$WS" DEST="$K0" QEMU="$CN/fakeq" MACHINE=mt_synth bash "$S/make_export.sh" >"$CN/mk0.log" 2>&1
chk "FAMILY 없음: build.sh 는 exynos 세트 (이전 동작)" "$(cn_has "$K0/scripts/build.sh" '--family exynos')" "yes"
chk "SURFACE 기본: shell + help"           "$(cn_has "$K0/run.sh" "--cmd 'help'")" "yes"

# 펌웨어 없는 키트
K2="$CN/kit_nofw"
WS="$WS" DEST="$K2" QEMU="$CN/fakeq" MACHINE=mt_synth BUNDLE_FIRMWARE=0 bash "$S/make_export.sh" >"$CN/mk2.log" 2>&1
chk "펌웨어 없는 키트: 종료코드 0"          "$?" "0"
chk "펌웨어 없는 키트: 컨테이너를 넣지 않는다" "$([ -f "$K2/firmware/preloader.img" ] && echo yes || echo no)" "no"
chk "펌웨어 없는 키트: 매체를 넣지 않는다"   "$([ -f "$K2/firmware/lu0.img" ] && echo yes || echo no)" "no"
chk "펌웨어 없는 키트: README.txt"           "$([ -s "$K2/firmware/README.txt" ] && echo yes || echo no)" "yes"
chk "펌웨어 없는 키트: SHA256SUMS 두 줄"     "$(wc -l < "$K2/firmware/SHA256SUMS" | tr -d ' ')" "2"
H1=$(awk '$2=="preloader.img"{print $1}' "$K2/firmware/SHA256SUMS")
if command -v sha256sum >/dev/null 2>&1; then H2=$(sha256sum "$WS/03_bootloader/preloader.img" | awk '{print $1}')
else H2=$(shasum -a 256 "$WS/03_bootloader/preloader.img" | awk '{print $1}'); fi
chk "펌웨어 없는 키트: 기록된 해시가 컨테이너의 것" "$H1" "$H2"
chk "펌웨어 없는 키트: lu_manifest.json 은 있다 (매체를 다시 만드는 근거)" "$([ -f "$K2/lu_manifest.json" ] && echo yes || echo no)" "yes"
chk "펌웨어 없는 키트: build_lu.py 를 넣는다" "$([ -f "$K2/scripts/build_lu.py" ] && echo yes || echo no)" "yes"
# 파일이 없으면 멈춘다, 같은 파일이면 돈다, 다르면 멈춘다, 건너뛰기는 명시해야 한다
R_NONE=$(cd "$K2" && perl -e 'alarm 60; exec @ARGV' bash run.sh 2>&1); RC_NONE=$?
chk "펌웨어 없는 키트: 파일이 없으면 run.sh 가 멈춘다" "$RC_NONE" "1"
chk "펌웨어 없는 키트: 없다고 알린다"        "$(printf '%s' "$R_NONE" | grep -c 'firmware/preloader.img 없음')" "1"
cp "$WS/03_bootloader/preloader.img" "$WS/fw/lu0.img" "$K2/firmware/"
R_OK=$(cd "$K2" && perl -e 'alarm 60; exec @ARGV' bash run.sh 2>&1)
chk "펌웨어 없는 키트: 같은 파일이면 돈다"    "$(printf '%s' "$R_OK" | grep -c 'FAKEQ ARGS:')" "1"
printf 'X' >> "$K2/firmware/lu0.img"
R_BAD=$(cd "$K2" && perl -e 'alarm 60; exec @ARGV' bash run.sh 2>&1); RC_BAD=$?
chk "펌웨어 없는 키트: 해시가 다르면 멈춘다"  "$RC_BAD" "1"
chk "펌웨어 없는 키트: 같은 재현이 아니라고 알린다" "$(printf '%s' "$R_BAD" | grep -c '같은 재현이 아닙니다')" "1"
chk "펌웨어 없는 키트: 해시 불일치에서는 QEMU 를 띄우지 않는다" "$(printf '%s' "$R_BAD" | grep -c 'FAKEQ ARGS:')" "0"
R_SKIP=$(cd "$K2" && SKIP_SUM_CHECK=1 perl -e 'alarm 60; exec @ARGV' bash run.sh 2>&1)
chk "펌웨어 없는 키트: SKIP_SUM_CHECK=1 이면 돈다" "$(printf '%s' "$R_SKIP" | grep -c 'FAKEQ ARGS:')" "1"

# =============================================================================
hdr "canon 7. 키트는 회차(run_full.sh)가 돈 조건으로 돈다: QEMU 인자와 시간 한도"

# 리뷰 지적: run.sh 에 -accel tcg,thread=single 이 없었고(혼합 머신), 시간 한도가 20초였고, 회차가 주지 않는
# -cpu cortex-a76 을 고정으로 넘겼다. 같은 워크스페이스로 run_full.sh 와 run.sh 를 모두 돌려 QEMU 가 받은
# 인자를 직접 비교한다 (-M, -m, -accel, -cpu).
local RQ KIND KW KK KS RF KF RT0 T0 ELAPSED OVSEC
RQ="$CN/recq"
cat > "$RQ" <<'EOF'
#!/usr/bin/env bash
# 받은 인자를 기록하는 가짜 QEMU. RECQ_SLEEP 이 있으면 그만큼 살아 있다 (시간 한도 시험용)
if [ "$1" = "--version" ]; then echo "fake qemu"; exit 0; fi
printf '%s\n' "$*" >> "$RECQ_OUT"
[ -n "${RECQ_SLEEP:-}" ] && sleep "$RECQ_SLEEP"
exit 0
EOF
chmod +x "$RQ"
cat > "$CN/qflags.py" <<'PY'
import sys
t = open(sys.argv[1]).read().split()
want = {"-M": "M", "-m": "m", "-accel": "accel", "-cpu": "cpu"}
got = {}
for i, a in enumerate(t[:-1]):
    if a in want:
        got[want[a]] = t[i + 1]
print(";".join("%s=%s" % (k, got.get(k, "-")) for k in ("M", "m", "accel", "cpu")))
PY
cn_mkws() {   # cn_mkws <이름> <머신 소스 한 줄> -> 워크스페이스 경로
    local w="$CN/$1"; mkdir -p "$w"/{03_bootloader,06_machine,07_logs,fw,02_unpacked}
    printf 'CONTAINER' > "$w/03_bootloader/preloader.img"; printf 'MEDIUM' > "$w/fw/lu0.img"
    printf '%s\n' "$2" > "$w/06_machine/machine_full.c"
    printf '### 우회 #1\n- 대상: a\n' > "$w/06_machine/bypasses.md"
    echo "$w"
}
for KIND in mixed plain; do
    if [ "$KIND" = "mixed" ]; then KS='static void handoff_tick(void) {}'; else KS='int x;'; fi
    KW=$(cn_mkws "rt_$KIND" "$KS")
    export RECQ_OUT="$CN/round_$KIND.txt"; : > "$RECQ_OUT"
    QEMU="$RQ" TIMEOUT=7 TIMEOUT_PROBE=0 bash "$S/run_full.sh" "$KW" mt_synth "$KW/03_bootloader/preloader.img" help 1 none >/dev/null 2>&1
    RF=$(python3 "$CN/qflags.py" "$RECQ_OUT")
    KK="$CN/kit_rt_$KIND"
    # CPU 는 일부러 준다: 혼합 머신에서는 넘기지 않아야 하고, 그 외에도 명시했을 때만 넘어간다
    WS="$KW" DEST="$KK" QEMU="$RQ" MACHINE=mt_synth SURFACE=none CPU=cortex-a76 bash "$S/make_export.sh" >/dev/null 2>&1
    export RECQ_OUT="$CN/kit_$KIND.txt"; : > "$RECQ_OUT"
    (cd "$KK" && perl -e 'alarm 60; exec @ARGV' bash run.sh >/dev/null 2>&1)
    KF=$(python3 "$CN/qflags.py" "$RECQ_OUT")
    if [ "$KIND" = "mixed" ]; then
        chk "회차($KIND): 한 TCG 스레드로 돈다 (handoff_tick)" "$RF" "M=mt_synth;m=2G;accel=tcg,thread=single;cpu=-"
        chk "키트($KIND): 회차와 같은 -M -m -accel, CPU 를 줘도 -cpu 는 없다" "$KF" "$RF"
    else
        chk "회차($KIND): -accel 도 -cpu 도 없다" "$RF" "M=mt_synth;m=2G;accel=-;cpu=-"
        # 회차는 -cpu 를 주지 않으므로 키트가 주는 것은 사용자가 CPU 를 명시한 이 경우뿐이다
        chk "키트($KIND): CPU 를 명시하면 그 값만 -cpu 로 넘어간다" "$KF" "M=mt_synth;m=2G;accel=-;cpu=cortex-a76"
        # CPU 를 주지 않은 키트는 회차와 인자가 완전히 같다
        WS="$KW" DEST="$KK.nocpu" QEMU="$RQ" MACHINE=mt_synth SURFACE=none bash "$S/make_export.sh" >/dev/null 2>&1
        export RECQ_OUT="$CN/kit_${KIND}_nocpu.txt"; : > "$RECQ_OUT"
        (cd "$KK.nocpu" && perl -e 'alarm 60; exec @ARGV' bash run.sh >/dev/null 2>&1)
        chk "키트($KIND): CPU 를 주지 않으면 회차와 같은 인자" "$(python3 "$CN/qflags.py" "$RECQ_OUT")" "$RF"
    fi
    # 시간 한도: 회차가 쓴 값(input_summary.json 의 timeout_s)을 따른다
    chk "키트($KIND): 시간 한도 기본값이 회차가 쓴 값(7초)" "$(grep -c 'RUN_TIMEOUT_S="${RUN_TIMEOUT_S:-7}"' "$KK/run.sh")" "1"
    chk "키트($KIND): 하니스가 그 한도를 쓴다 (--timeout)" "$(grep -c -- '--timeout "$RUN_TIMEOUT_S"' "$KK/run.sh")" "1"
done
# 한도를 알려 주는 기록이 없으면 run_full.sh 의 기본값과 같다 (20초 같은 값을 따로 두지 않는다)
RT0=$(sed -n 's/^TIMEOUT="${TIMEOUT:-\([0-9][0-9]*\)}"$/\1/p' "$S/run_full.sh")
chk "run_full.sh 의 TIMEOUT 기본값을 찾았다" "$(printf '%s' "$RT0" | grep -cE '^[0-9]+$')" "1"
KW=$(cn_mkws rt_nosum 'int x;')
WS="$KW" DEST="$CN/kit_nosum" QEMU="$RQ" MACHINE=mt_synth bash "$S/make_export.sh" >/dev/null 2>&1
chk "키트: 기록이 없으면 시간 한도 기본값은 run_full.sh 의 기본값" "$(grep -c "RUN_TIMEOUT_S=\"\${RUN_TIMEOUT_S:-$RT0}\"" "$CN/kit_nosum/run.sh")" "1"
chk "키트: 옛 20초 한도가 남지 않았다" "$(grep -c -e '--timeout 20 ' -e ':-20}' "$CN/kit_nosum/run.sh")" "0"
# 내보낼 때 RUN_TIMEOUT_S 를 주면 그 값이 기록보다 이긴다
WS="$CN/rt_plain" DEST="$CN/kit_rt_env" QEMU="$RQ" MACHINE=mt_synth RUN_TIMEOUT_S=45 bash "$S/make_export.sh" >/dev/null 2>&1
chk "키트: 내보낼 때 준 RUN_TIMEOUT_S 가 기록보다 우선" "$(grep -c 'RUN_TIMEOUT_S="${RUN_TIMEOUT_S:-45}"' "$CN/kit_rt_env/run.sh")" "1"
# 돌릴 때 같은 이름으로 덮을 수 있고, 하니스가 실제로 그 한도로 끊는다 (가짜 QEMU 가 30초 산다)
export RECQ_OUT="$CN/kit_ov.txt"; : > "$RECQ_OUT"
T0=$SECONDS
(cd "$CN/kit_rt_plain" && RECQ_SLEEP=30 RUN_TIMEOUT_S=3 perl -e 'alarm 60; exec @ARGV' bash run.sh >/dev/null 2>&1)
ELAPSED=$((SECONDS - T0))
OVSEC=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["timeout_s"])' "$CN/kit_rt_plain/out/input_summary.json" 2>/dev/null)
chk "키트: 돌릴 때 RUN_TIMEOUT_S 로 덮으면 하니스가 그 한도를 쓴다" "$OVSEC" "3.0"
chk "키트: 한도에서 끊긴다 (30초 사는 QEMU 가 20초 안에 끝남)" "$([ "$ELAPSED" -lt 20 ] && echo yes || echo no)" "yes"
unset RECQ_OUT

# 키트는 이 시험이 만든 폴더 안에만 생긴다 (저장소에 남기지 않는다)
chk "저장소에 rehost_exports 가 생기지 않았다" "$([ -e "$REPO/rehost_exports" ] && echo yes || echo no)" "no"

    rm -rf "$CN"
}
cn_main
parts_finish
