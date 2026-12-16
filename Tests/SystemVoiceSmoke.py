"""Exercise the installed extension via macOS, including offline rendering."""
from pathlib import Path
import subprocess
import tempfile
import wave
import array
import sys

app = Path("/Applications/Pocket Voice.app")
if not app.exists():
    app = Path.home() / "Applications/Pocket Voice.app"
host = str(app / "Contents/MacOS/PocketVoice")

def run(*args, timeout=10):
    try:
        return subprocess.check_output(args, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        sys.exit(f"Timed out after {timeout}s: {args[0]}")

voices = run(host, "--list")
assert "pocket-voice.synthesizer." in voices and "Alba" in voices, voices
print(voices.strip(), flush=True)
with tempfile.TemporaryDirectory() as tmp:
    output = Path(tmp) / "alba.wav"
    run("say", "-v", "Alba (Pocket TTS)", "-o", str(output),
        "--data-format=LEI16@24000", "Hello. This is Alba reading on your Mac.", timeout=15)
    with wave.open(str(output)) as audio:
        rate = audio.getframerate()
        assert 0.8 < audio.getnframes()/rate < 12, audio.getnframes()/rate
        samples = array.array("h", audio.readframes(audio.getnframes()))
        loud = [i for i, x in enumerate(samples) if abs(x) > 500]
        assert len(loud) > 1000 and loud[0] < rate, "Silent or delayed speech"
        print(f"Alba rendered {len(samples)/rate:.2f}s, peak {max(samples)}")

    durations = []
    for wpm in (100, 180, 320):
        output = Path(tmp) / f"alba-{wpm}.wav"
        run("say", "-v", "Alba (Pocket TTS)", "-r", str(wpm), "-o", str(output),
            "--data-format=LEI16@24000", "On a quiet morning, a small blue bird landed on the garden fence.", timeout=20)
        with wave.open(str(output)) as audio:
            duration = audio.getnframes() / audio.getframerate()
            durations.append(duration)
            print(f"{wpm} wpm: {duration:.2f}s")
    slow, normal, fast = durations
    assert slow > normal * 1.25 and normal > fast * 1.25, "Speaking rate ignored"

    # Measure only internal silence, excluding the leading and trailing padding.
    for marker in ("•", "-", "*"):
        items = ("Revenue increased by 20%", "Expenses decreased by 10%", "Profit improved by 30%")
        text = "\n".join(f"{marker} {item}" for item in items)
        output = Path(tmp) / "items.wav"
        run("say", "-v", "Alba (Pocket TTS)", "-o", str(output),
            "--data-format=LEI16@24000", "--", text, timeout=20)
        with wave.open(str(output)) as audio:
            samples = array.array("h", audio.readframes(audio.getnframes()))
            interval = audio.getframerate() // 200
        audible = [i for i in range(0, len(samples), interval)
                   if max(map(abs, samples[i:i+interval])) >= 260]
        gaps = [(b - a - interval) / (200 * interval) for a, b in zip(audible, audible[1:])
                if b - a > 70 * interval]
        assert len(gaps) == 2 and all(0.39 <= gap <= 0.56 for gap in gaps), (marker, gaps)
        print(f"{marker} item pauses: {gaps} seconds")
