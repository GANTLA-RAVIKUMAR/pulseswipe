#!/usr/bin/env python3
"""One-off: insert viewCount values into the 14 curated seed cards."""
import re
import sys
from pathlib import Path

PATH = Path(__file__).resolve().parent.parent / "lib" / "demo_data.dart"
VIEWS = [12400, 8600, 21300, 34200, 18900, 11400, 89400, 17800, 9900, 65400, 14300, 42300, 29900, 23500]
EXPECTED_IDS = [
    "local-metro", "local-monsoon", "local-bakery",
    "stock-sensex", "stock-rbi", "stock-ev",
    "sports-cricket", "sports-sprinter", "sports-football",
    "movies-trailer", "movies-cannes",
    "tech-gemini", "tech-foldable", "tech-upi",
]


def main() -> int:
    text = PATH.read_text(encoding="utf-8")
    ids = re.findall(r"id:\s*'([^']+)'", text.split("seedContacts")[0])
    if ids != EXPECTED_IDS:
        print(f"ERROR: card ids mismatch: {ids}", file=sys.stderr)
        return 1
    if "viewCount" in text:
        print("viewCount already present, nothing to do")
        return 0
    values = iter(VIEWS)

    def repl(match):
        return f"{match.group(0)}\n    viewCount: {next(values)},"

    new_text, n = re.subn(r"    likeCount: \d+,", repl, text)
    if n != len(VIEWS):
        print(f"ERROR: replaced {n} likeCount lines, expected {len(VIEWS)}", file=sys.stderr)
        return 1
    PATH.write_text(new_text, encoding="utf-8")
    print(f"inserted viewCount into {n} seed cards")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
