#!/usr/bin/env bash
# tests/parts/family_kit.sh - 계열 자료 묶음: family_kit.py, 프로필의 평면 키, 계열 지식표 형식,
# registry 의 담당 등록, stage_map.py 의 stage_hints 읽기.
#
# 실제 MediaTek 이미지는 쓰지 않는다. 마지막 절만 SBOOT_MT_FIXTURES 가 lk-verified.img 가 든
# 폴더를 가리킬 때 실행한다 (저장소에 복사하지 않는다).
. "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"

FK="$S/family_kit.py"
FT="$ROOT/family_kit"; rm -rf "$FT"; mkdir -p "$FT"
export PYTHONDONTWRITEBYTECODE=1        # 시험이 저장소 안에 .pyc 를 남기지 않게

# 검사용 파이썬 도우미는 임시 폴더에 만든다 (맨 아래에서 폴더째 지운다)
cat > "$FT/hints_check.py" <<'PY'
import importlib.util, json, os, re, sys
sys.dont_write_bytecode = True
scripts, path, name = sys.argv[1:4]
try:
    spec = importlib.util.spec_from_file_location("stage_map", os.path.join(scripts, "stage_map.py"))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    hints = m.load_profile_hints(name)
except Exception as exc:                     # noqa: BLE001 - 시험이라 사유를 그대로 낸다
    print(f"IMPORT_FAIL {exc.__class__.__name__}: {exc}"); sys.exit(0)
text = open(path, encoding="utf-8").read()
block = re.search(r"^stage_hints:\s*$(.*?)(?=^\S|\Z)", text, re.M | re.S).group(1)
want = {}
for line in block.splitlines():
    mm = re.match(r"\s+([a-z0-9_]+):\s*(\[.*\])\s*$", line)
    if mm: want[mm.group(1)] = json.loads(mm.group(2))
bad = [k for k, v in want.items() if hints.get(k) != v]
print("OK" if want and not bad and len(want) == 7 else f"MISMATCH keys={sorted(want)} bad={bad}")
PY
cat > "$FT/hints_override.py" <<'PY'
import importlib.util, os, sys
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("stage_map", os.path.join(sys.argv[1], "stage_map.py"))
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
h = m.load_profile_hints("mediatek")
print("OK" if h != m.DEFAULT_HINTS and "sspm" in h["power_fw"] and "bl31" in h["el3_monitor"] else "DEFAULTS")
PY
cat > "$FT/table_format.py" <<'PY'
import os, re, sys
kdir = sys.argv[1]
def tables(path):
    """파일 안의 표들: [(header_cells, [data_rows])]. 셀은 이스케이프되지 않은 | 로 나눈다."""
    out, cur = [], None
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if not line.startswith("|"):
            cur = None; continue
        cells = [c.strip() for c in re.split(r"(?<!\\)\|", line.strip())[1:-1]]
        if cur is None:
            cur = [cells, []]; out.append(cur); continue
        if all(re.fullmatch(r":?-+:?", c) for c in cells): continue    # 구분선
        cur[1].append(cells)
    return out
uni = tables(os.path.join(kdir, "faults_unified.md"))
mt = tables(os.path.join(kdir, "faults_mediatek.md"))
uni_counts = {len(h) for h, _ in uni}
problems = []
if not mt: problems.append("표 없음")
names = []
for h, rows in mt:
    if len(h) not in uni_counts: problems.append(f"열 수 {len(h)} 가 faults_unified.md 에 없는 형식")
    if h[0] != "name": problems.append(f"첫 열이 name 이 아님: {h[0]}")
    for r in rows:
        if len(r) != len(h): problems.append(f"{r[0]}: 열 {len(r)} != {len(h)}")
        m = re.fullmatch(r"`([a-z0-9_]+)`", r[0])
        if not m: problems.append(f"이름 칸이 `snake_case` 가 아님: {r[0]}")
        else: names.append(m.group(1))
if len(names) != len(set(names)): problems.append("이름 중복")
print("OK %d" % len(names) if not problems else "; ".join(problems))
PY
cat > "$FT/registry_check.py" <<'PY'
import re, sys, os
root = sys.argv[1]
reg = open(os.path.join(root, "fixers/registry.yaml"), encoding="utf-8").read()
reg_nc = "\n".join(l.split("#", 1)[0] if not l.lstrip().startswith("#") else "" for l in reg.splitlines())

def block(name):
    m = re.search(r"^  %s:\n(.*?)(?=^  \S|^\S|\Z)" % re.escape(name), reg_nc, re.M | re.S)
    return m.group(1) if m else ""
def handles(name):
    b = block(name)
    m = re.search(r"^    handles:(.*?)(?=^    [a-z_]+:|\Z)", b, re.M | re.S)
    return set(re.findall(r"[A-Za-z0-9_]+", m.group(1))) if m else set()
build = set(re.findall(r"[A-Za-z0-9_]+", (re.search(r"^build_layer:\s*\[(.*?)\]", reg_nc, re.M | re.S) or [None, ""])[1]))

out = []
st = handles("fixer-storage")
need = {"msdc_dma_rerun", "msdc_basic_len", "msdc_write_lost", "emmc_36bit_addr", "emmc_wp_group"}
out.append("storage_new=%s" % ("OK" if need <= st else "MISSING:" + ",".join(sorted(need - st))))
out.append("storage_old=%s" % ("OK" if {"poll_stall", "partition_table_unavailable"} <= st else "LOST"))
out.append("storage_knowledge=%s" % ("OK" if "knowledge/faults_storage.md" in block("fixer-storage") else "NO"))
order = [reg.find(k) for k in ("  fixer-general:", "unmapped_policy:")]
out.append("general_in_fixers=%s" % ("OK" if 0 < order[0] < order[1] else "NO"))

# faults_storage.md 의 eMMC 절 이름은 전부 fixer-storage 가 담당
fs = open(os.path.join(root, "knowledge/faults_storage.md"), encoding="utf-8").read()
sec = re.search(r"^## eMMC controller.*?(?=^## )", fs, re.M | re.S)
emmc, in_names = set(), False       # `| name |` 표의 행만 (마일스톤 표는 제외)
for line in (sec.group(0).splitlines() if sec else []):
    if line.startswith("| name |"): in_names = True; continue
    if not line.startswith("|"): in_names = False; continue
    m = re.match(r"^\| `([a-z0-9_]+)` \|", line)
    if in_names and m: emmc.add(m.group(1))
out.append("emmc_rows=%d" % len(emmc))
out.append("emmc_owned=%s" % ("OK" if emmc and emmc <= st else "MISSING:" + ",".join(sorted(emmc - st))))

# faults_mediatek.md 의 담당 칸 ↔ registry
bad = []
for line in open(os.path.join(root, "knowledge/faults_mediatek.md"), encoding="utf-8"):
    cells = [c.strip() for c in re.split(r"(?<!\\)\|", line.strip())[1:-1]]
    if len(cells) != 5 or not re.fullmatch(r"`[a-z0-9_]+`", cells[0]): continue
    name, owner = cells[0].strip("`"), cells[3]
    m = re.match(r"`(fixer-[a-z0-9-]+)`", owner)
    if m:
        if name not in handles(m.group(1)): bad.append(f"{name} 가 {m.group(1)} handles 에 없음")
    elif owner.startswith("**build layer"):
        if name not in build: bad.append(f"{name} 가 build_layer 에 없음")
    else:   # 담당 없음: 어느 fixer 의 handles 에도 있으면 안 된다
        if any(name in handles(f) for f in re.findall(r"^  (fixer-[a-z0-9-]+):", reg_nc, re.M)):
            bad.append(f"{name} 은 담당 없음인데 handles 에 있음")
out.append("mediatek_rows_registered=%s" % ("OK" if not bad else "; ".join(bad)))
print("\n".join(out))
PY

# JSON 한 필드를 꺼낸다 (문자열은 그대로, 나머지는 JSON 으로)
jget() { python3 -c '
import json, sys
d = json.load(sys.stdin); v = d.get(sys.argv[1], "<없음>")
print(v if isinstance(v, str) else json.dumps(v, ensure_ascii=False))' "$1"; }

hdr "family_kit.py - 세 프로필"
for fam in mediatek exynos generic; do
  OUT=$(cd / && python3 "$FK" "$fam"); RC=$?
  chk "$fam: 종료코드 0"           "$RC" "0"
  chk "$fam: family 필드"          "$(printf '%s' "$OUT" | jget family)" "$fam"
  chk "$fam: 프로필 경로"          "$(printf '%s' "$OUT" | jget profile)" "profiles/$fam.yaml"
  chk "$fam: 가리키는 파일이 전부 있음" "$(printf '%s' "$OUT" | jget missing)" "<없음>"
done
OUT=$(python3 "$FK" mediatek)
chk "mediatek: 계열 지식표"        "$(printf '%s' "$OUT" | jget knowledge)" '["knowledge/faults_mediatek.md"]'
chk "mediatek: 진행 가이드"        "$(printf '%s' "$OUT" | jget runbook)" "knowledge/runbook_mediatek.md"
for fam in exynos generic; do
  OUT=$(python3 "$FK" "$fam")
  chk "$fam: 계열 지식표 없음(빈 목록)" "$(printf '%s' "$OUT" | jget knowledge)" "[]"
  chk "$fam: 진행 가이드 없음(빈 문자열)" "$(printf '%s' "$OUT" | jget runbook)" ""
done
OUT=$(python3 "$FK" "$REPO/profiles/mediatek.yaml")
chk "경로로 읽어도 같은 결과"      "$(printf '%s' "$OUT" | jget knowledge)" '["knowledge/faults_mediatek.md"]'
chk "플러그인 안 경로는 상대로 표기" "$(printf '%s' "$OUT" | jget profile)" "profiles/mediatek.yaml"

hdr "family_kit.py - 합성 프로필, 대체, 오류"
# 키가 없는 프로필
printf 'name: bare\ndescription: no kit keys\nchain:\n  container_format: flat\n' > "$FT/bare.yaml"
OUT=$(python3 "$FK" "$FT/bare.yaml"); RC=$?
chk "키 없음: 종료코드 0"          "$RC" "0"
chk "키 없음: 빈 지식표"           "$(printf '%s' "$OUT" | jget knowledge)" "[]"
chk "키 없음: 빈 가이드"           "$(printf '%s' "$OUT" | jget runbook)" ""
chk "키 없음: family 는 name 값"   "$(printf '%s' "$OUT" | jget family)" "bare"
# 키가 있는 프로필: 따옴표 · 줄 끝 주석 · 같은 이름의 들여쓴 키(읽지 않아야 한다)
cat > "$FT/full.yaml" <<'YAML'
name: synth
knowledge: ["knowledge/a.md", 'knowledge/b.md' ,knowledge/c.md]   # 줄 끝 주석
runbook: "knowledge/r.md"   # 줄 끝 주석
kernel:
  knowledge: [decoy.md]
  runbook: decoy_runbook.md
YAML
OUT=$(python3 "$FK" "$FT/full.yaml"); RC=$?
chk "키 있음: 종료코드 0"          "$RC" "0"
chk "키 있음: 목록 3개(따옴표·주석 처리)" "$(printf '%s' "$OUT" | jget knowledge)" '["knowledge/a.md", "knowledge/b.md", "knowledge/c.md"]'
chk "키 있음: 가이드(들여쓴 같은 이름은 무시)" "$(printf '%s' "$OUT" | jget runbook)" "knowledge/r.md"
chk "키 있음: 플러그인에 없는 파일을 missing 으로"  "$(printf '%s' "$OUT" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["missing"]))')" "4"
# CRLF 로 저장된 프로필
printf 'name: crlf\r\nknowledge: [knowledge/x.md]\r\nrunbook: knowledge/y.md\r\n' > "$FT/crlf.yaml"
OUT=$(python3 "$FK" "$FT/crlf.yaml")
chk "CRLF 프로필도 같은 값"        "$(printf '%s' "$OUT" | jget runbook)" "knowledge/y.md"
# 모르는 계열은 generic 으로 대체하고 note 를 남긴다
OUT=$(python3 "$FK" no_such_family); RC=$?
chk "없는 계열: 종료코드 0"        "$RC" "0"
chk "없는 계열: generic 으로 대체" "$(printf '%s' "$OUT" | jget family)" "generic"
chk "없는 계열: note 가 있음"      "$(printf '%s' "$OUT" | python3 -c 'import json,sys; print("note" in json.load(sys.stdin))')" "True"
OUT=$(python3 "$FK" "bad name"); RC=$?
chk "이상한 이름도 generic 대체(경로 이탈 없음)" "$RC $(printf '%s' "$OUT" | jget family)" "0 generic"
# 읽지 못하는 프로필은 종료코드 2 (stdout 에는 같은 모양의 JSON + error)
OUT=$(python3 "$FK" "$FT/none.yaml" 2>/dev/null); RC=$?
chk "없는 파일: 종료코드 2"        "$RC" "2"
chk "없는 파일: error 필드가 있음" "$(printf '%s' "$OUT" | python3 -c 'import json,sys; print("error" in json.load(sys.stdin))')" "True"
mkdir -p "$FT/adir.yaml"
python3 "$FK" "$FT/adir.yaml" >/dev/null 2>&1; chk "디렉터리: 종료코드 2" "$?" "2"
printf '\xff\xfe\x00bad' > "$FT/bad_utf8.yaml"
python3 "$FK" "$FT/bad_utf8.yaml" >/dev/null 2>&1; chk "인코딩 오류: 종료코드 2" "$?" "2"
python3 "$FK" >/dev/null 2>&1; chk "인자 없음: 종료코드 1" "$?" "1"
python3 -c "import ast,sys; ast.parse(open(sys.argv[1], encoding='utf-8').read())" "$FK"
chk "family_kit.py 문법"           "$?" "0"

hdr "프로필의 평면 키가 가리키는 파일"
for f in "$REPO"/profiles/*.yaml; do
  n=$(basename "$f" .yaml)
  chk "$n: knowledge: 와 runbook: 가 0열 한 줄" \
      "$(grep -cE '^(knowledge:[ ]*\[.*\]|runbook:)' "$f")" "2"
  OUT=$(python3 "$FK" "$f")
  # 이름이 가리키는 파일마다 실제로 있는지
  MISS=$(printf '%s' "$OUT" | python3 -c '
import json, os, sys
d = json.load(sys.stdin); root = sys.argv[1]
files = d["knowledge"] + ([d["runbook"]] if d["runbook"] else [])
print(" ".join(p for p in files if not os.path.isfile(os.path.join(root, p))))' "$REPO")
  chk "$n: 가리키는 파일이 전부 있음" "$MISS" ""
done
if command -v ruby >/dev/null 2>&1; then
  for f in "$REPO"/profiles/*.yaml; do
    ruby -ryaml -e 'YAML.safe_load(File.read(ARGV[0]))' "$f" >/dev/null 2>&1
    chk "$(basename "$f"): 엄격한 YAML 로 읽힌다" "$?" "0"
  done
else
  echo "  (ruby 없음 - 엄격한 YAML 검사는 건너뜀)"
fi

hdr "stage_map.py 가 stage_hints 를 그대로 읽는다"
for n in mediatek exynos generic; do
  RES=$(python3 "$FT/hints_check.py" "$S" "$REPO/profiles/$n.yaml" "$n")
  chk "$n: 일곱 가지 힌트를 한 줄씩 읽음" "$RES" "OK"
done
RES=$(python3 "$FT/hints_override.py" "$S")
chk "mediatek 힌트가 기본값을 덮어씀" "$RES" "OK"

hdr "지식표 행 형식 (faults_mediatek.md ↔ faults_unified.md)"
RES=$(python3 "$FT/table_format.py" "$REPO/knowledge")
chk "faults_mediatek.md 의 표가 faults_unified.md 와 같은 열 수" "${RES%% *}" "OK"
chk "faults_mediatek.md 행 수(정지점 이름)"  "${RES#OK }" "7"

hdr "registry.yaml - 담당 등록과 지식표의 일치"
RES=$(python3 "$FT/registry_check.py" "$REPO")
for key in storage_new storage_old storage_knowledge general_in_fixers emmc_owned mediatek_rows_registered; do
  chk "registry: $key" "$(printf '%s\n' "$RES" | sed -n "s/^$key=//p")" "OK"
done
EMMC_ROWS=$(printf '%s\n' "$RES" | sed -n 's/^emmc_rows=//p')
chk "faults_storage.md eMMC 절의 행 수" "$EMMC_ROWS" "6"

hdr "에이전트 프롬프트에 계열 자료가 연결됨"
for a in fixer-memory fixer-el3 fixer-bootflow fixer-kernel fixer-storage fixer-general; do
  grep -q 'Family knowledge:' "$REPO/agents/$a.md" && grep -q 'Runbook:' "$REPO/agents/$a.md"
  chk "$a: 계열 지식·가이드를 읽으라는 문장" "$?" "0"
done
grep -q 'Runbook:' "$REPO/agents/supervisor.md"
chk "supervisor: 가이드를 라우팅·계층 판정에 쓴다" "$?" "0"
grep -q 'Family knowledge:' "$REPO/agents/fault-classifier.md"
chk "fault-classifier: 계열 지식표를 읽는다" "$?" "0"
grep -q 'first-ranked fixer runs' "$REPO/agents/fault-classifier.md"
chk "fault-classifier: '첫 순위만 실행' 서술이 없다" "$?" "1"
grep -q 'up to three candidates' "$REPO/agents/fault-classifier.md"
chk "fault-classifier: 최대 3명을 순서대로 묻는다" "$?" "0"
# 떠돌던 registry 줄이 입력 표 안(첫 '## ' 절 앞)으로 들어왔다
chk "fault-classifier: registry 입력 줄의 위치" \
    "$(awk '/^\| registry \|/{r=NR} /^## Before naming/{b=NR} END{print (r>0 && r<b) ? "ok" : "no"}' "$REPO/agents/fault-classifier.md")" "ok"
grep -q -- '--arch arm32' "$REPO/agents/static-analyzer.md" && grep -q 'carve_check' "$REPO/agents/static-analyzer.md"
chk "static-analyzer: carve 단계에 --arch" "$?" "0"
grep -q 'memdump_plan.json' "$REPO/agents/static-analyzer.md" && grep -q '<channel>' "$REPO/agents/static-analyzer.md"
chk "static-analyzer: memdump_plan.json 과 세 번째 열" "$?" "0"

# 실제 MediaTek 이미지가 있을 때만: LK 는 arch 와 무관하게 full 이다 (arm32 는 문자열 기준, arm64 는
# 문자열이 모자라도 컨테이너 헤더가 선언한 크기만큼 있으므로 - integration 14)
if [ -n "${SBOOT_MT_FIXTURES:-}" ] && [ -f "$SBOOT_MT_FIXTURES/lk-verified.img" ] \
   && python3 -c 'import capstone' >/dev/null 2>&1; then
  hdr "실제 LK 이미지 (SBOOT_MT_FIXTURES)"
  A32=$(python3 "$S/carve_disasm.py" --arch arm32 carve_check "$SBOOT_MT_FIXTURES/lk-verified.img" | sed -n 's/^is_full: //p')
  A64=$(python3 "$S/carve_disasm.py" --arch arm64 carve_check "$SBOOT_MT_FIXTURES/lk-verified.img" | sed -n 's/^is_full: //p')
  chk "LK: arm32 기준 full"          "$A32" "True"
  chk "LK: arm64 기준도 full (컨테이너 헤더가 선언한 크기만큼 있음)" "$A64" "True"
fi

rm -rf "$FT"
parts_finish
