"""Pieces of the screen recordings.

Halfway through a gesture there's no way to take a picture, so the robot writes
down when it was holding its finger still, and this cuts those moments out of
Xcode's recording of the test: a few of them side by side, or a piece of video.
"""

import json
import os
import re
import shutil
import subprocess
from datetime import datetime
from pathlib import Path

# Seconds to move every cut by. The recording starts a little after the test, and
# the robot notices the end of a gesture a little late: together, about a second.
OFFSET = float(os.environ.get("VIDEO_OFFSET", -1))
LONGEST = 20
# Seconds more around each piece, and how many frames a strip has.
SPARE = 1
FRAMES = 6


def describe(video):
    """The recording's length, and when it says it was made."""
    told = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration:format_tags=creation_time", "-of", "json", video],
        capture_output=True, text=True)
    if told.returncode:
        print(f"   couldn't read {video.name}: {told.stderr.strip()}")
        return 0, None
    details = json.loads(told.stdout)["format"]
    made = details.get("tags", {}).get("creation_time")
    return float(details.get("duration", 0)), datetime.fromisoformat(made.replace("Z", "+00:00")).timestamp() if made else None


def start_of(video, stamp, moments):
    """When the recording starts. Xcode doesn't say which of its times that is,
    so it's the one that leaves every moment of the test inside the video."""
    length, made = describe(video)
    for guess in (made, stamp, stamp - length if stamp else None):
        if guess and all(guess - 2 <= m["from"] and m["to"] <= guess + length + 2 for m in moments):
            return guess
    return None


def cut(folder, items, moments, target, test):
    """Cuts every moment out. Gives back each one with its file's name."""
    videos = [i for i in items if Path(i["exportedFileName"]).suffix.lower() in (".mp4", ".mov")]
    if not moments:
        return
    if not shutil.which("ffmpeg"):
        print("   no ffmpeg (brew install ffmpeg): the gestures go without pictures")
        return
    for item in videos:
        video = folder / item["exportedFileName"]
        if (start := start_of(video, item.get("timestamp"), moments)) is None:
            continue
        for moment in moments:
            # The second isn't exact: with one more on each side, what happens is always in the piece.
            before, after = SPARE, SPARE if moment["isClip"] else 0
            where = max(moment["from"] - start + OFFSET - before, 0)
            length = min(max(moment["to"] - moment["from"], 0.4) + before + after, LONGEST)
            name = re.sub(r"[^\w.-]+", "-", f"{moment['id']}__{moment['name']}")
            if moment["isClip"]:
                file, how = target / f"{name}.mp4", ["-vf", "scale=-2:900", "-an", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
            else:
                file, how = target / f"{name}.strip.jpg", ["-vf", f"fps={FRAMES / length},scale=-2:900,tile={FRAMES}x1:padding=12", "-frames:v", "1"]
            made = subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(where), "-t", str(length), "-i", video, *how, file], capture_output=True, text=True)
            if made.returncode or not file.exists():
                print(f"   couldn't cut «{moment['name']}» out of {test}: {made.stderr.strip()[-200:]}")
            else:
                yield moment, file.name
        return
    print(f"   {test}: its recording isn't there, or its times don't match. Look at it in run.xcresult")
