"""A44.6: prepare verified CC0 originals for the Godot audio bank.
Download originals from source pages while signed in; do not scrape previews.
Usage: python prepare_whisperwood_audio.py ORIGINALS DEST
Requires ffmpeg and Python 3. DEST must not exist.
"""
import array
import hashlib
import json
import math
import pathlib
import subprocess
import sys
import tempfile
import wave

RATE = 48000
# id, creator, title, original extension, output channels, loop
SOURCES = {
    "wind": (405140, "Mjeno", "Autumn leaves falling on forest floor, moderate wind (loopable)", "wav", 2, True),
    "birds": (723913, "Magnesus", "Forest birds - ambient seamless loop", "wav", 1, False),
    "crickets": (521843, "MrFossy", "Outdoors_Night_CricketsLoop.wav", "wav", 1, False),
    "leaves": (729439, "Magnesus", "Rusle of leaves", "flac", 1, False),
    "waterfall": (511077, "Nox_Sound", "Ambiance_Waterfall_Loop_02.wav", "wav", 1, True),
    "creek": (405138, "Mjeno", "Tiny trickling forest creek (loopable)", "wav", 1, True),
}

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def condition(samples, channels, loop):
    frames = len(samples) // channels
    if frames < RATE // 2:
        raise ValueError("Recording too short")
    peak = max(abs(v) for v in samples)
    if peak < 100:
        raise ValueError("Silent recording")
    # Limit boost to 12 dB and ceiling to -3 dBFS. Never clip.
    gain = min(4.0, 32767 * 10 ** (-3 / 20) / peak)
    samples = array.array("h", (round(v * gain) for v in samples))
    if loop:
        # Crossfade tail into head and discard the consumed tail. At the wrap
        # the next sample is adjacent to the pre-crossfade tail in the source.
        overlap = min(RATE // 5, frames // 8)
        for frame in range(overlap):
            blend = .5 - .5 * math.cos(math.pi * frame / (overlap - 1))
            for ch in range(channels):
                i = frame * channels + ch
                tail = (frames - overlap + frame) * channels + ch
                samples[i] = round(samples[tail] * (1 - blend) + samples[i] * blend)
        del samples[(frames - overlap) * channels:]
    else:
        fade = min(RATE // 10, frames // 4)
        for frame in range(fade):
            gain = .5 - .5 * math.cos(math.pi * frame / (fade - 1))
            for ch in range(channels):
                i = frame * channels + ch
                j = (frames - 1 - frame) * channels + ch
                samples[i] = round(samples[i] * gain)
                samples[j] = round(samples[j] * gain)
    return samples

def main():
    source, dest = map(pathlib.Path, sys.argv[1:])
    files = {role: source / (str(spec[0]) + "." + spec[3]) for role, spec in SOURCES.items()}
    for path in files.values():
        if not path.is_file():
            raise FileNotFoundError("Original licensed recording required: " + str(path))
        if not 1000 < path.stat().st_size <= 100 * 1024 * 1024:
            raise ValueError("Invalid original size")
    if dest.exists():
        raise FileExistsError(dest)
    dest.parent.mkdir(parents=True, exist_ok=True)
    # Atomic directory publication: incomplete or invalid banks stay out of the game.
    with tempfile.TemporaryDirectory(dir=dest.parent) as temporary:
        bank = pathlib.Path(temporary) / "bank"
        bank.mkdir()
        rows = []
        for role, (sid, author, title, ext, channels, loop) in SOURCES.items():
            src = files[role]
            out = bank / (role + ".wav")
            raw = subprocess.check_output(["ffmpeg", "-nostdin", "-v", "error", "-i", str(src), "-map", "0:a:0", "-af", "highpass=f=32", "-ar", str(RATE), "-ac", str(channels), "-f", "s16le", "-"])
            samples = array.array("h")
            samples.frombytes(raw)
            if sys.byteorder != "little":
                samples.byteswap()
            if not RATE // 2 <= len(samples) // channels <= 120 * RATE:
                raise ValueError("Unexpected recording duration: " + role)
            samples = condition(samples, channels, loop)
            peak = max(abs(v) for v in samples)
            if not 100 < peak <= 23200:
                raise ValueError("Invalid conditioned peak: " + role)
            frames = len(samples) // channels
            if sys.byteorder != "little":
                samples.byteswap()
            with wave.open(str(out), "wb") as handle:
                handle.setnchannels(channels)
                handle.setsampwidth(2)
                handle.setframerate(RATE)
                handle.writeframes(samples.tobytes())
            rows.append({"role": role, "title": title, "author": author,
                         "source": f"https://freesound.org/people/{author}/sounds/{sid}/",
                         "license": "CC0-1.0", "license_url": "https://creativecommons.org/publicdomain/zero/1.0/",
                         "license_checked": "2026-12-01", "source_sha256": sha(src),
                         "file": out.name, "sha256": sha(out), "seconds": frames / RATE,
                         "channels": channels, "sample_rate": RATE, "loop": loop,
                         "transform": "32Hz highpass, bounded peak normalization, PCM16, loop crossfade or edge fade",
                         "art_approved": False})
        (bank / "manifest.json").write_text(json.dumps({"version": "A44.6", "files": rows, "license": "CC0-1.0"}, indent=2) + "\n")
        bank.rename(dest)
    print("KINDRIA_A44_6_AUDIO_INTAKE_PASS recordings=6")

if __name__ == "__main__":
    main()
