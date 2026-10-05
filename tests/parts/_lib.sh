#!/usr/bin/env bash
# tests/parts/_lib.sh - 영역별 시험 파일의 공용 도우미.
#
# smoke.sh 가 이 폴더의 *.sh 를 source 하면 ok/bad/chk/hdr/new_ws 가 이미 정의되어 있어
# 그대로 쓴다. 단독으로 실행하면(bash tests/parts/<이름>.sh) 여기서 같은 함수를 정의하고
# 끝에 자기 요약을 출력한다. 병렬로 작업하는 사람이 서로의 미완성 수정에 영향받지 않고
# 자기 영역만 시험할 수 있게 하려는 장치다.
#
# 각 부분 파일의 형식:
#     #!/usr/bin/env bash
#     . "$(dirname "${BASH_SOURCE[0]}")/_lib.sh"
#     hdr "영역 이름"
#     ... chk "설명" "$실제" "$기대" ...
#     parts_finish
if ! declare -F chk >/dev/null 2>&1; then
  REPO="${REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
  S="$REPO/scripts"; export REPO
  ROOT="${ROOT:-$(mktemp -d)}"
  PASS=0; FAIL=0; PARTS_STANDALONE=1
  ok()  { PASS=$((PASS+1)); printf '  \033[32mPASS\033[0m %s\n' "$1"; }
  bad() { FAIL=$((FAIL+1)); printf '  \033[31mFAIL\033[0m %s\n' "$1"; [ -n "${2:-}" ] && printf '        %s\n' "$2"; }
  chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "기대=$3  실제=$2"; fi; }
  hdr() { printf '\n\033[1m== %s ==\033[0m\n' "$1"; }
  new_ws() {   # $1 = name -> echoes workdir
    local wd="$ROOT/$1"; mkdir -p "$wd/06_machine" "$wd/07_logs" "$wd/fw"
    printf '### 우회1\n- 대상: t\n- 이유: r\n- 방법: m\n- 부작용: s\n' > "$wd/06_machine/bypasses.md"
    echo "$wd"
  }
  BIN="$ROOT/bin"; mkdir -p "$BIN"
  if ! command -v timeout >/dev/null 2>&1; then
    printf '#!/usr/bin/env bash\nshift; exec "$@"\n' > "$BIN/timeout"; chmod +x "$BIN/timeout"
  fi
  export PATH="$BIN:$PATH"
fi

parts_finish() {   # 단독 실행일 때만 요약과 종료코드를 낸다
  [ -n "${PARTS_STANDALONE:-}" ] || return 0
  printf '\n\033[1m── 결과: %d 통과 / %d 실패 ──\033[0m\n' "$PASS" "$FAIL"
  [ "$FAIL" -eq 0 ]
}
