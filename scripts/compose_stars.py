#!/usr/bin/env python3
"""Write the original Bandroom miniature 星河 (Starlight) to Art/Stars.csv.

Song.demo(true) supplies the tempo (96 BPM), meter (4/4), track gains and
section labels. Each line below is one voice in a bar. D5:3 means D5 for
three sixteenths. A dash rests, and unused space at the end stays silent.
"""

from pathlib import Path

PIANO, ORGAN, HARP, ZHENG, ERHU = 0, 5, 6, 7, 8
VIOLIN, CELLO, FLUTE, HORN, TIMPANI = 9, 11, 13, 17, 21
SCALE = {"C#": 1, "D": 2, "E": 4, "F#": 6, "G": 7, "A": 9, "B": 11}

# 拨弦 · The zheng leaps down a fourth. The harp fills the gaps in its line.
PLUCKS = [
    {  # D
        PIANO: "D2:8 A2:6",
        HARP: "D3:2 A3:2 F#4:3 -:3 D4:2 F#4:4",
        ZHENG: "D5:3 A4:1 B4:2 F#5:4 E5:2 D5:3",
    },
    {  # Bm
        PIANO: "B2:8 F#3:6",
        HARP: "F#3:2 B3:2 D4:4 -:2 D4:2 B3:4",
        ZHENG: "B4:6 A4:2 F#4:3 E4:1 D4:3",
    },
    {  # G
        PIANO: "G2:8 D3:7",
        HARP: "G3:2 B3:2 D4:5 -:2 D4:4",
        ZHENG: "-:2 D4:2 E4:1 F#4:1 A4:2 B4:4 D5:4",
        CELLO: "-:8 G3:7",
    },
    {  # A
        PIANO: "A2:8 E3:4 C#4:3",
        HARP: "E4:4 B3:2 E4:2 A4:3",
        ZHENG: "E5:4 D5:2 B4:2 A4:5",
        CELLO: "E3:8 A2:6",
        ERHU: "-:14 E4:2",
    },
]

# 对话 · The erhu turns the opening gesture upwards. Flute answers above it.
DIALOGUE = [
    {  # D
        PIANO: "D3:6 A3:2 D4:6",
        ZHENG: "-:4 A3:3 -:3 F#4:4",
        ERHU: "F#4:3 E4:1 D4:2 A4:4 B4:2 A4:4",
        CELLO: "D2:10 A2:5",
    },
    {  # Bm
        PIANO: "B2:6 F#3:2 B3:6",
        HARP: "-:2 D4:2 F#4:4 B4:4",
        ERHU: "F#4:6 D4:5",
        FLUTE: "-:6 B4:2 D5:3 E5:1 F#5:3",
        CELLO: "B2:12",
    },
    {  # G
        PIANO: "B2:6 D3:2 G3:6",
        ZHENG: "-:6 D4:4 B4:4",
        ERHU: "-:10 E4:2 D4:4",
        FLUTE: "G5:3 D5:1 E5:2 B5:4 A5:2 G5:3",
        CELLO: "G2:8 D3:6",
    },
    {  # A
        PIANO: "A2:6 E3:2 A3:5",
        HARP: "-:8 E4:2 A4:2 C#5:2 E5:2",
        ERHU: "E4:4 A4:3 B4:1 A4:5",
        FLUTE: "E5:6 C#5:3",
        CELLO: "A2:13",
        HORN: "-:8 E4:7",
    },
]

# 合奏 · The violin stretches the leap into a sixth, then hands it back to
# the zheng. Staggered releases leave the final high D room to ring.
ENSEMBLE = [
    {  # Bm
        ORGAN: "F#3:14",
        HARP: "B3:2 D4:2 F#4:3 -:3 B4:4",
        ERHU: "D4:6 F#4:4 A4:2 B4:4",
        VIOLIN: "F#5:3 D5:1 B4:2 G5:2 F#5:4 D5:4",
        CELLO: "B2:14",
        HORN: "B3:14",
        TIMPANI: "B2:4",
    },
    {  # G
        ORGAN: "G3:14",
        ZHENG: "D4:2 -:2 A4:2 B4:4",
        ERHU: "G4:6 E4:2 D4:7",
        VIOLIN: "B4:4 D5:2 E5:2 G5:5",
        CELLO: "G2:14",
        FLUTE: "-:10 B5:2 A5:2 G5:2",
        HORN: "B3:10",
    },
    {  # A
        ORGAN: "E3:13",
        HARP: "A3:2 E4:2 A4:4 C#5:4",
        ERHU: "A4:6 E4:6",
        VIOLIN: "E5:4 D5:4 C#5:5",
        CELLO: "A2:13",
        FLUTE: "A5:6 G5:2 E5:4",
        HORN: "A3:13",
        TIMPANI: "A2:4 -:8 A2:2",
    },
    {  # D
        ORGAN: "A3:8",
        HARP: "D3:4 D4:2 F#4:4",
        ZHENG: "D5:3 A4:1 B4:2 F#5:2 E5:2 D5:4",
        VIOLIN: "F#4:10",
        CELLO: "D2:9",
        HORN: "D4:8",
        TIMPANI: "D2:4",
    },
]


def compose():
    """Return rows of track ID, MIDI key, absolute onset and duration."""
    rows = []
    for bar, voices in enumerate(PLUCKS + DIALOGUE + ENSEMBLE):
        for track, line in voices.items():
            step = 0
            for token in line.split():
                note, length = token.split(":")
                duration = int(length)
                if duration < 1 or step + duration > 16:
                    raise ValueError(f"Invalid duration at bar {bar + 1}, track {track}")
                if note != "-":
                    key = 12 * (int(note[-1]) + 1) + SCALE[note[:-1]]
                    rows.append((track, key, bar * 16 + step, duration))
                step += duration
    return sorted(rows, key=lambda row: (row[2], row[0]))


if __name__ == "__main__":
    score = compose()
    path = Path(__file__).resolve().parents[1] / "Art" / "Stars.csv"
    path.write_text("".join(f"{t},{n},{s},{d}\n" for t, n, s, d in score), encoding="ascii")
    print(f"Wrote {len(score)} notes to {path.name}")
