"""Builds the launch video's soundtrack: a music bed arranged from GarageBand's
Apple Loops (read from /Library, never copied into the repository: Apple's
license allows them in your own soundtracks, not as files), with the sound
effects from sound.py on top, mixed to -14 LUFS, true peak -1 dBTP.

The story is in the music: it plays thin, like a phone call, from the moment
macOS takes the mic, and opens up to full quality with drums and bass on the
frame Steadio puts the mic back.

Usage: python3 mix.py <sfx.wav> <out.wav> [bed name, see BEDS]
"""

import json
import re
import subprocess
import sys
from pathlib import Path

LOOPS = Path("/Library/Audio/Apple Loops/Apple/07 Chillwave")
FPS = 30
LENGTH = 18.0
BAR = 80  # frames: 90 BPM, 20 frames a beat
FIX = 134  # the frame Steadio puts the mic back: a downbeat
TAKEN, ENDCARD = 54, 454

# Chillwave loop sets at 90 BPM, each in one key: (file, length in bars, gain dB)
# for the pad, guitar and bass. All share the drum loop.
BEDS = {
    "harmonic-waves": (("Harmonic Waves Synth Pad.caf", 4, 0),
                       ("Harmonic Waves Guitar.caf", 4, -7),
                       ("Harmonic Waves Bass.caf", 4, -3)),
    "transporter": (("Transporter Synth Pad.caf", 2, 0),
                    ("Transporter Guitar.caf", 2, -7),
                    ("Transporter Bass.caf", 2, -3)),
    "soft-waves": (("Soft Waves Synth.caf", 2, 0),
                   ("Soft Waves Harmonic Guitar.caf", 2, -7),
                   ("Soft Waves Bass.caf", 2, -3)),
}
BEAT = ("Reverse Hat Beat 01.caf", 2, -5)


def s(frame):
    return f"{frame / FPS:.4f}"


def ramp(a, b):
    """0 before frame a, 1 after frame b, linear in between."""
    return f"clip((t-{s(a)})/{(b - a) / FPS:.4f},0,1)"


def loop_input(name, bars):
    """ffmpeg input args for a loop, trimmed so its bar lines fall on FIX."""
    length = bars * BAR
    start = (-FIX) % length  # where in the loop frame 0 sits
    return ["-stream_loop", "-1", "-i", str(LOOPS / name)], s(start)


def run(cmd):
    return subprocess.run(cmd, check=True, capture_output=True, text=True)


def loudness(path):
    out = run(["ffmpeg", "-hide_banner", "-i", str(path), "-af",
               "loudnorm=print_format=json", "-f", "null", "-"]).stderr
    return json.loads(re.search(r"\{[^}]*\}", out, re.S).group(0))


def main(sfx, out, name="harmonic-waves"):
    PAD, GUITAR, BASS = BEDS[name]
    work = Path(out).parent
    bed = work / f"bed-{name}.wav"

    inputs, chains = [], []
    for k, (name, bars, db) in enumerate((PAD, GUITAR, BASS, BEAT)):
        args, start = loop_input(name, bars)
        inputs += args
        chains.append(f"[{k}:a]aresample=48000,atrim=start={start}:duration={LENGTH},"
                      f"asetpts=PTS-STARTPTS,volume={db}dB[l{k}]")

    full_before = f"(1-{ramp(TAKEN, TAKEN + 4)})"
    graph = chains + [
        # Pad and guitar: the bed from the start. Guitar leaves at the endcard.
        f"[l1]volume='1-{ramp(ENDCARD - 6, ENDCARD + 3)}':eval=frame[g]",
        "[l0][g]amix=inputs=2:normalize=0,asplit[a1][a2]",
        # Before the mic is taken and after the fix: full quality.
        f"[a1]volume='{ramp(0, 18)}*({full_before}+gte(t,{s(FIX)}))"
        f"*(1-{ramp(462, 540)})':eval=frame[full]",
        # In between: band-limited like a call, dipping just before the fix.
        f"[a2]highpass=f=400,lowpass=f=2800,highpass=f=400,lowpass=f=2800,volume=2dB,"
        f"volume='{ramp(TAKEN, TAKEN + 4)}*lt(t,{s(FIX)})*(1-0.75*{ramp(FIX - 8, FIX)})'"
        f":eval=frame[call]",
        # Drums and bass drop in on the fix and leave before the endcard impact.
        f"[l2][l3]amix=inputs=2:normalize=0,"
        f"volume='gte(t,{s(FIX)})*(1-{ramp(ENDCARD - 8, ENDCARD - 1)})':eval=frame[drop]",
        "[full][call][drop]amix=inputs=3:normalize=0[bed]",
    ]
    run(["ffmpeg", "-y", "-v", "error", *inputs, "-filter_complex", ";".join(graph),
         "-map", "[bed]", "-ac", "2", "-ar", "48000", "-t", str(LENGTH), str(bed)])

    # Bed at about -21 LUFS, effects over it, then the whole mix to -14 LUFS.
    bed_gain = -21 - float(loudness(bed)["input_i"])
    premix = work / "premix.wav"
    run(["ffmpeg", "-y", "-v", "error", "-i", str(bed), "-i", str(sfx), "-filter_complex",
         f"[0:a]volume={bed_gain:.2f}dB[b];[1:a]volume=-6dB[f];"
         "[b][f]amix=inputs=2:normalize=0", "-ar", "48000", str(premix)])
    gain = -14 - float(loudness(premix)["input_i"])
    run(["ffmpeg", "-y", "-v", "error", "-i", str(premix), "-af",
         f"volume={gain:.2f}dB,alimiter=limit=0.84:level=false,aresample=192000,"
         "alimiter=limit=0.84:level=false,aresample=48000", str(out)])
    final = loudness(out)
    print(f"mix: {final['input_i']} LUFS, true peak {final['input_tp']} dBTP")


main(*sys.argv[1:4])
