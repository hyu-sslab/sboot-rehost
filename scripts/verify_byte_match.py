#!/usr/bin/env python3
"""
verify_byte_match.py — 검증 #2 (출력 byte-match) + #3 (소스 negative) 단독 실행용.
scripts/verify.py 가 같은 판정을 내장하고 있으며, 이 스크립트는 개별 확인용이다.

콘솔은 게스트 콘솔이다: QEMU 호스트 진단 줄(`qemu-system-aarch64: ...`)은 빼고,
--memdump-log 가 있으면 그 커널 로그를 더한다. 소스는 정규식이 아니라 verify_gates.py 의
렉서로 읽어, 머신이 출력할 수 있는 리터럴만 콘솔과 대조한다 (주석·호스트 진단·객체 이름 제외).

사용법:
  verify_byte_match.py <bl3.bin> <console.txt> <machine.c> [--memdump-log kernel_N.log]

출력: JSON
  {
    "tokens": N,
    "missing_in_bl3": [...],   # 출력에는 있는데 BL3 에 없는 토큰 (실패면 #2 FAIL)
    "leak_in_src": [...],      # 콘솔에 나타나는 머신 C 의 출력 리터럴 (실패면 #3 FAIL)
    "byte_match_pass": bool,
    "source_neg_pass": bool
  }
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import verify_gates as vg  # noqa: E402


def check(bl3_path, console_path, source_path, memdump_path=None):
    with open(bl3_path, "rb") as fh:
        bl3 = fh.read()
    guest = vg.read_guest_console(console_path, memdump_path)
    out = guest["bytes"]

    # 3 글자 이상 alnum 토큰 추출
    tokens = set(re.findall(rb"[\w\-]{3,}", out))

    # 너무 짧거나 흔한 영어 단어는 흔히 변수명과 충돌하므로 5 글자 이상만 센다
    long_tokens = {t for t in tokens if len(t) >= 5}

    missing_in_bl3 = sorted(
        [t.decode("latin-1") for t in tokens if bl3.find(t) < 0]
    )
    try:
        res = vg.source_negative([vg.analyze_file(source_path)], guest)
        leak_in_src = sorted({lk["text"] for lk in res["leaks"]})
        timed_out = False
    except vg.ScanTimeout:
        leak_in_src, timed_out = [], True

    return {
        "tokens": len(tokens),
        "long_tokens_checked": len(long_tokens),
        "host_lines_dropped": guest["host_dropped"],
        "missing_in_bl3": missing_in_bl3,
        "leak_in_src": leak_in_src,
        "byte_match_pass": len(missing_in_bl3) == 0,
        # 검사하지 못한 것은 통과가 아니다
        "source_neg_pass": len(leak_in_src) == 0 and not timed_out,
    }


def main():
    args = sys.argv[1:]
    memdump = None
    if "--memdump-log" in args:
        i = args.index("--memdump-log")
        memdump = args[i + 1] if i + 1 < len(args) else None
        del args[i:i + 2]
    if len(args) < 3:
        print(__doc__)
        sys.exit(1)
    result = check(args[0], args[1], args[2], memdump)
    print(json.dumps(result, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
