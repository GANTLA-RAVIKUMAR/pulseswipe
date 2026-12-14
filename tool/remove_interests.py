#!/usr/bin/env python3
"""Remove the 'Your interests' bars section + unused profile local from
ProfilePage in lib/main.dart (algorithm stays internal; the bars only
showed zeros and outdated Dislike text)."""
import sys
from pathlib import Path

PATH = Path(__file__).resolve().parent.parent / "lib" / "main.dart"
lines = PATH.read_text(encoding="utf-8").splitlines(keepends=True)

title_idx = next(
    (i for i, l in enumerate(lines) if "Your interests (feed learns from you)" in l),
    None,
)
if title_idx is None:
    print("ERROR: interests title not found")
    raise SystemExit(1)

start = title_idx
while not lines[start].strip().startswith("const SizedBox(height: 28)"):
    start -= 1
end = next(i for i in range(title_idx, len(lines)) if lines[i].rstrip("\n") == "            ],")
removed = "".join(lines[start:end])
assert "LinearProgressIndicator" in removed and "Your interests" in removed
new_lines = lines[:start] + lines[end:]
new_lines = [
    l for l in new_lines if l.strip() != "final profile = state.profile;"
]
deleted = len(lines) - len(new_lines)
PATH.write_text("".join(new_lines), encoding="utf-8")
print(f"removed {deleted} lines (interests section + unused profile local)")
if deleted < 40:
    print("ERROR: unexpectedly few lines removed", file=sys.stderr)
    raise SystemExit(1)
