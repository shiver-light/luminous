"""Generate original, deterministic mechanical clock cues for the Debug time exception."""

from pathlib import Path
import math
import random
import struct
import wave

RATE = 22_050
DEST = Path(__file__).resolve().parents[1] / "Luminous/Resources/Sounds"
DEST.mkdir(parents=True, exist_ok=True)


def render(name: str, duration: float, pitch: float, spring: float = 0.0) -> None:
    rng = random.Random(name)
    frames = []
    for sample in range(round(duration * RATE)):
        t = sample / RATE
        impact = math.exp(-t * 95) * (
            math.sin(2 * math.pi * pitch * t)
            + 0.38 * math.sin(2 * math.pi * pitch * 2.13 * t)
            + 0.12 * rng.uniform(-1, 1)
        )
        winding = spring * math.exp(-t * (22 if duration < 0.2 else 12)) * (
            math.sin(2 * math.pi * (pitch * 0.43 * t + 75 * t * t))
            + 0.09 * rng.uniform(-1, 1)
        )
        release = 0.0
        if duration > 0.2:
            release = 0.16 * math.exp(-t * 8) * math.sin(2 * math.pi * 425 * t)
        amplitude = max(-1, min(1, 0.33 * (impact + winding + release)))
        frames.append(struct.pack("<h", int(amplitude * 32767)))
    with wave.open(str(DEST / f"easter_egg_{name}.wav"), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(b"".join(frames))


render("tick", 0.055, 1650)
render("deep_tick", 0.075, 1050)
render("clockwork", 0.105, 850, spring=0.65)
render("clockwork_release", 0.150, 710, spring=0.85)
render("release", 0.350, 610, spring=0.55)
