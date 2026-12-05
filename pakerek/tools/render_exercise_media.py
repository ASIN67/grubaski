"""Render the atlas demonstrations as silent H.264 loops and WebP posters."""

import argparse
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from functools import partial
from pathlib import Path
from tempfile import TemporaryDirectory

from exercise_art import Stage
from exercise_motions import MOTIONS


VIDEO_SIZE = (640, 360)
POSTER_SIZE = (560, 315)
FPS = 24
SECONDS = 4
ALTERNATING = "alternating-lateral-lunge-with-overhead-reach"


def ease(fraction):
    return fraction * fraction * (3 - 2 * fraction)


def rep(phase):
    if phase < .12 or phase >= .94:
        return 0
    if phase < .45:
        return ease((phase - .12) / .33)
    if phase <= .56:
        return 1
    return 1 - ease((phase - .56) / .38)


def pose(exercise, amount):
    stage = Stage()
    MOTIONS[exercise](stage, amount)
    return stage


def motion_bounds(exercise):
    first = -8 if exercise == ALTERNATING else 0
    boxes = [pose(exercise, step / 8).image.getbbox() for step in range(first, 9)]
    return (min(box[0] for box in boxes) - 5, min(box[1] for box in boxes) - 5,
            max(box[2] for box in boxes) + 5, max(box[3] for box in boxes) + 5)


def render(ffmpeg, output, exercise):
    bounds = motion_bounds(exercise)
    with TemporaryDirectory(prefix="pakerek-frames-", dir=output) as working:
        clip = Path(working, exercise + ".mp4")
        poster = clip.with_suffix(".webp")
        command = [
            ffmpeg, "-hide_banner", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
            "-s:v", f"{VIDEO_SIZE[0]}x{VIDEO_SIZE[1]}", "-r", str(FPS), "-i", "pipe:0",
            "-an", "-c:v", "libx264", "-profile:v", "main", "-pix_fmt", "yuv420p",
            "-preset", "fast", "-crf", "22", "-threads", "1", "-movflags", "+faststart", str(clip),
        ]
        with subprocess.Popen(command, stdin=subprocess.PIPE) as encoder:
            for index in range(FPS * SECONDS):
                phase = index / (FPS * SECONDS)
                amount = rep(phase)
                if exercise == ALTERNATING:
                    amount = (1 if phase < .5 else -1) * rep((phase * 2) % 1)
                encoder.stdin.write(pose(exercise, amount).frame(VIDEO_SIZE, bounds).tobytes())
            encoder.stdin.close()
            if encoder.wait() != 0:
                raise subprocess.CalledProcessError(encoder.returncode, command)
        pose(exercise, .77).frame(POSTER_SIZE, bounds).save(poster, "WEBP", quality=88)
        clip.replace(output / clip.name)
        poster.replace(output / poster.name)
    return exercise


def main():
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", default=shutil.which("ffmpeg"), help="Path to the FFmpeg executable.")
    parser.add_argument("--output", type=Path, default=root / "assets" / "technique")
    parser.add_argument("--exercise", nargs="+", choices=MOTIONS, default=tuple(MOTIONS))
    args = parser.parse_args()
    if args.ffmpeg is None:
        try:
            from imageio_ffmpeg import get_ffmpeg_exe
        except ImportError:
            parser.error("FFmpeg was not found. Pass --ffmpeg or install imageio-ffmpeg.")
        args.ffmpeg = get_ffmpeg_exe()
    args.output.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=4) as threads:
        for exercise in threads.map(partial(render, args.ffmpeg, args.output), args.exercise):
            print(f"Rendered {exercise}", flush=True)


if __name__ == "__main__":
    main()
