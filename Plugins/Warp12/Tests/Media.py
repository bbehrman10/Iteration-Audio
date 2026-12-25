"""Integration checks for the app's file path. Only uses the two bundled loops."""
from array import array
from math import isfinite
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parents[1]
RENDER = ROOT / ".build/release/Render"
ORBIT, RELAY = [ROOT / "Resources" / name for name in ("Orbit.wav", "Relay.wav")]


def ffmpeg(*args):
    return run(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-n", *args],
               check=True, capture_output=True).stdout


def samples(path):
    return ffmpeg("-i", path, "-f", "f32le", "-ac", "2", "-")


def render(source, dest, *args, reject=False):
    result = run([RENDER, source, dest, *map(str, args)], capture_output=True)
    if reject:
        assert result.returncode in (1, 2), result
    else:
        assert result.returncode == 0, result
    return result.stdout.decode()


def formats(tmp):
    original = samples(ORBIT)
    for extension, source, encoder, frames, tempo in [
        ("aiff", ORBIT, ["-ar", "44100", "-ac", "1"], 330750, "128.0"),
        ("flac", ORBIT, ["-c:a", "flac"], 360000, "128.0"),
        ("mp3", ORBIT, ["-c:a", "libmp3lame", "-q:a", "1"], 360000, "128.0"),
        ("m4a", RELAY, ["-c:a", "aac", "-b:a", "224k"], 529655, "174.0"),
    ]:
        src = tmp / f"Sample Test.{extension}"
        dst = tmp / f"dry-{extension}.wav"
        ffmpeg("-i", source, *encoder, src)
        line = render(src, dst, 0, 2, 7, 0)
        assert f"{tempo} BPM" in line and f"{frames} frames" in line, line
        pcm = samples(dst)
        assert len(pcm) == frames * 8
        values = array("f", pcm)
        assert all(map(isfinite, values)) and 0.25 < max(values) < 1
        if extension == "aiff":
            assert values[0::2] == values[1::2]
        if extension == "flac":
            assert pcm == original
    print("Audio files • mono AIFF, FLAC, MP3 and M4A imports, tempo detection and WAV exports passed")


def bounces(tmp):
    original = samples(ORBIT)
    for mode in range(12):
        full = tmp / f"track-{mode}.wav"
        build = tmp / f"build-{mode}.wav"
        segment = tmp / f"rise-{mode}.wav"
        render(ORBIT, full, 128, 2, mode, "--drop", 5.5)
        stereo = samples(full)
        assert len(stereo) == len(original)
        assert stereo[:84000*8] == original[:84000*8]
        assert stereo[264000*8:] == original[264000*8:]
        assert stereo[84000*8:264000*8] != original[84000*8:264000*8]
        render(ORBIT, build, 128, 4, mode)
        render(ORBIT, segment, 128, 4, mode, "--build-only")
        wet = samples(build)
        assert len(wet) == 450000*8
        assert wet[len(original):] == original[:90000*8]
        assert wet[:len(original)] == samples(segment)
    print("WAV • all 12 modes, precise drop, whole clip, trimmed rise and dry return passed")


def bad_input(tmp):
    bad = tmp / "unreadable.wav"
    bad.write_bytes(b"invalid")
    out = tmp / "no-output.wav"
    render(bad, out, 128, 4, 1, reject=True)
    render(ORBIT, out, 128, 2, 1, "--drop", 1, reject=True)
    render(ORBIT, out, 128, 4, -1, reject=True)
    render(ORBIT, bad, 128, 2, 1, reject=True)
    render(bad, bad, 128, 4, 1, reject=True)
    assert not out.exists() and bad.read_bytes() == b"invalid"
    print("File safety • unreadable input, invalid settings and occupied destinations rejected")


if __name__ == "__main__":
    with TemporaryDirectory(dir=ROOT / ".build") as work:
        directory = Path(work)
        formats(directory)
        bounces(directory)
        bad_input(directory)
