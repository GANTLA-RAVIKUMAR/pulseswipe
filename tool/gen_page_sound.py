#!/usr/bin/env python3
"""Generate assets/sounds/page_turn.wav (paper-turn whoosh, 0.35s).

Filtered noise with a swell/decay envelope — no external samples.
Run: python tool/gen_page_sound.py
"""
import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds" / "page_turn.wav"
SR = 44100
DUR = 0.35


def main():
    rng = random.Random(7)
    n = int(SR * DUR)
    prev = 0.0
    frames = []
    for i in range(n):
        progress = i / n
        env = math.sin(math.pi * min(progress * 1.15, 1.0)) ** 1.5 * (1 - progress * 0.35)
        white = rng.uniform(-1, 1)
        prev += 0.18 * (white - prev)  # crude lowpass -> papery noise
        val = max(-1.0, min(1.0, prev * env * 0.9))
        frames.append(struct.pack("<h", int(val * 32767)))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(b"".join(frames))
    print(f"wrote {OUT} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
