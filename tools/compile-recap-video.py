#!/usr/bin/env python3
"""Compile a chapter-marked supercut MP4 of 'Last Time' recap segments from Lectern recordings.

Reads a course's lecture `playback_cache` entries from Lectern's SQLite database,
downloads only each lecture's recap window via HTTP range requests (`ffmpeg -ss ... -i <url>`),
and concatenates them with stream copy (`-c copy`) plus MP4 chapter markers.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import re
import sqlite3
import subprocess
import sys
from pathlib import Path


DEFAULT_DB = Path.home() / "Library/Application Support/Lectern/lectern.sqlite"

START_CUES = (
    "last time we talked",
    "last time we were",
    "last time we",
    "so last time",
    "our story so far",
    "let's go through our recap",
    "let's talk about where we are",
    "what have we been talking about so far",
    "give the big picture",
    "taking stock",
)

END_CUES = (
    "before i get started on today's material",
    "before i get started on new material",
    "before i get started on this continuation",
    "before i get started on that",
    "so today,",
    "so, today",
    "all right, so today",
    "all right so today",
    "so today we're",
    "so today we'll",
    "today, i'm going to",
    "today i'm gonna",
    "today we're gonna",
    "today we're going to",
    "and today,",
    "remainder of today",
)


def detect_recap_window(captions: list[dict], max_end: float = 1500.0) -> tuple[float, float] | None:
    """Heuristically locate (start_sec, end_sec) of the opening recap in captions."""
    if not captions:
        return None

    start_sec: float | None = None
    for cap in captions:
        st = float(cap.get("start", 0.0))
        if st > 300:
            break
        low = cap.get("text", "").lower()
        if any(cue in low for cue in START_CUES):
            start_sec = max(0.0, st - 1.0)
            break

    if start_sec is None:
        return None

    end_sec: float | None = None
    for cap in captions:
        st = float(cap.get("start", 0.0))
        if st <= start_sec + 30.0:
            continue
        if st > max_end:
            break
        low = cap.get("text", "").lower()
        if any(cue in low for cue in END_CUES):
            end_sec = st
            break

    if end_sec is None or end_sec - start_sec < 20.0:
        return None
    return (start_sec, end_sec)


def fmt_ts(sec: float) -> str:
    total = int(round(sec))
    h, rem = divmod(total, 3600)
    m, s = divmod(rem, 60)
    return f"{h:d}:{m:02d}:{s:02d}" if h else f"{m:02d}:{s:02d}"


def probe_duration(path: Path) -> float:
    out = subprocess.check_output(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(path),
        ],
        text=True,
    ).strip()
    return float(out)


def escape_ffmeta(text: str) -> str:
    return (
        text.replace("\\", "\\\\")
        .replace("=", "\\=")
        .replace(";", "\\;")
        .replace("#", "\\#")
        .replace("\n", " ")
    )


def fetch_clip(
    lecture_num: int,
    url: str,
    start: float,
    end: float,
    out_path: Path,
    force: bool = False,
) -> Path:
    if out_path.exists() and out_path.stat().st_size > 10_000 and not force:
        return out_path

    tmp_path = out_path.with_suffix(".part.mp4")
    if tmp_path.exists():
        tmp_path.unlink()

    duration = max(1.0, end - start)
    cmd = [
        "ffmpeg",
        "-y",
        "-loglevel",
        "error",
        "-ss",
        f"{start:.3f}",
        "-i",
        url,
        "-t",
        f"{duration:.3f}",
        "-c",
        "copy",
        "-avoid_negative_ts",
        "make_zero",
        "-movflags",
        "+faststart",
        str(tmp_path),
    ]
    subprocess.run(cmd, check=True)
    tmp_path.replace(out_path)
    return out_path


def load_lectures(db_path: Path, course_slug: str) -> dict[int, dict]:
    con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    rows = con.execute(
        """
        SELECT r.id, r.courseID, r.number, r.rawTitle, r.fileUnder, r.section, r.start, p.json
        FROM recordings r
        JOIN courses c ON c.id = r.courseID
        JOIN playback_cache p ON p.recordingID = r.id
        WHERE c.slug = ? AND r.kind = 'lecture' AND r.isJunk = 0 AND r.isHidden = 0 AND r.id > 0
        ORDER BY r.number
        """,
        (course_slug,),
    ).fetchall()
    con.close()

    result: dict[int, dict] = {}
    for rid, course_id, num, raw_title, file_under, section, start_str, pjson in rows:
        if num is None:
            continue
        pc = json.loads(pjson)
        mp4_url = pc.get("mp4URL")
        if not mp4_url:
            continue
        result[int(num)] = {
            "id": int(rid),
            "courseID": int(course_id),
            "number": int(num),
            "rawTitle": raw_title,
            "fileUnder": file_under,
            "section": section,
            "start": start_str,
            "mp4URL": mp4_url,
            "playback": pc,
            "captions": pc.get("captions") or [],
        }
    return result


def register_in_lectern(
    db_path: Path,
    course_slug: str,
    display_name: str,
    out_path: Path,
    final_dur: float,
    lectures: dict[int, dict],
    chapter_entries: list[dict],
) -> int:
    """Insert or update a local recap supercut recording in Lectern's SQLite DB."""
    import datetime
    import hashlib

    sample = next(iter(lectures.values()))
    course_id = sample["courseID"]
    sample_pc = sample["playback"]

    # Deterministic negative recording ID so it never collides with Leccap IDs
    # and is preserved across Leccap refreshes.
    digest = hashlib.sha256(f"{course_slug}:{out_path.name}".encode()).digest()
    rec_id = -(100_000 + (int.from_bytes(digest[:4], "big") % 800_000))
    player_key = f"local-{course_slug}-{out_path.stem}"

    # Place right after the latest lecture so it appears at the top of the course
    # without shifting any existing lecture numbers.
    now_str = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S.000")

    slide_times: list[dict] = []
    stitched_captions: list[dict] = []
    stitched_transcript: list[dict] = []

    for idx, ch in enumerate(chapter_entries, start=1):
        offset = ch["offset_sec"]
        slide_times.append({"number": idx, "seconds": offset})

        # Add a chapter header line in the transcript for easy navigation/search
        header_end = min(offset + 2.0, offset + ch["dur_sec"])
        stitched_captions.append(
            {"start": offset, "end": header_end, "text": f"— {ch['title']} —"}
        )
        stitched_transcript.append(
            {
                "start": offset,
                "end": header_end,
                "text": f"— {ch['title']} —",
                "source": "leccap",
                "changes": [],
            }
        )

        lec = lectures[ch["lecture"]]
        win_start = ch["clip_start"]
        win_end = ch["clip_end"]
        for cap in lec["captions"]:
            st = float(cap.get("start", 0.0))
            en = float(cap.get("end", st))
            if en < win_start or st > win_end:
                continue
            shifted_st = offset + max(0.0, st - win_start)
            shifted_en = offset + min(ch["dur_sec"], max(0.0, en - win_start))
            txt = cap.get("text", "").strip()
            if not txt:
                continue
            stitched_captions.append({"start": shifted_st, "end": shifted_en, "text": txt})
            stitched_transcript.append(
                {
                    "start": shifted_st,
                    "end": shifted_en,
                    "text": txt,
                    "source": "leccap",
                    "changes": [],
                }
            )

    playback_info = {
        "mp4URL": out_path.resolve().as_uri(),
        "frameSize": sample_pc.get("frameSize", {"width": 1920, "height": 800}),
        "slidesRect": sample_pc.get("slidesRect", {"x": 0, "y": 0, "w": 1280, "h": 800}),
        "videoRect": sample_pc.get("videoRect", {"x": 1280, "y": 0, "w": 640, "h": 360}),
        "slideTimes": slide_times,
        "whiteboard": [],
        "whiteboardFolder": None,
        "showWhiteboard": False,
        "captions": stitched_captions,
    }

    con = sqlite3.connect(str(db_path))
    try:
        with con:
            con.execute(
                """
                INSERT INTO recordings (
                    id, playerKey, courseID, rawTitle, fileUnder, start, duration,
                    kind, section, isJunk, isHidden, number, topic, captionStatus, transcriptState
                ) VALUES (?, ?, ?, ?, ?, ?, ?, 'lecture', ?, 0, 0, NULL, ?, 'ready', 'final')
                ON CONFLICT(id) DO UPDATE SET
                    rawTitle = excluded.rawTitle,
                    duration = excluded.duration,
                    topic = excluded.topic,
                    isJunk = 0,
                    isHidden = 0,
                    captionStatus = 'ready',
                    transcriptState = 'final'
                """,
                (
                    rec_id,
                    player_key,
                    course_id,
                    display_name,
                    sample["fileUnder"],
                    now_str,
                    final_dur,
                    sample["section"],
                    display_name,
                ),
            )
            con.execute(
                """
                INSERT INTO renames (recordingID, name) VALUES (?, ?)
                ON CONFLICT(recordingID) DO UPDATE SET name = excluded.name
                """,
                (rec_id, display_name),
            )
            con.execute(
                """
                INSERT INTO playback_cache (recordingID, json) VALUES (?, ?)
                ON CONFLICT(recordingID) DO UPDATE SET json = excluded.json
                """,
                (rec_id, json.dumps(playback_info)),
            )
            con.execute(
                """
                INSERT INTO transcripts (recordingID, json) VALUES (?, ?)
                ON CONFLICT(recordingID) DO UPDATE SET json = excluded.json
                """,
                (rec_id, json.dumps(stitched_transcript)),
            )
    finally:
        con.close()

    return rec_id


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Compile a chapter-marked supercut MP4 of lecture recap segments."
    )
    parser.add_argument("--course", required=True, help="Course slug in Lectern DB (e.g. demo402)")
    parser.add_argument("--out", required=True, help="Output MP4 path")
    parser.add_argument("--db", default=str(DEFAULT_DB), help="Path to lectern.sqlite")
    parser.add_argument(
        "--manifest",
        help="Optional JSON manifest of [{lecture, title, start, end}] overriding auto-detection",
    )
    parser.add_argument(
        "--cache-dir",
        help="Directory for cached per-lecture clip MP4s (defaults to <out_dir>/<out_stem>_clips)",
    )
    parser.add_argument("--workers", type=int, default=4, help="Parallel ffmpeg fetch workers")
    parser.add_argument("--title", default="Lecture Recaps Supercut", help="MP4 metadata title")
    parser.add_argument(
        "--register-in-lectern",
        action="store_true",
        help="Also register the compiled MP4 as a local recording inside Lectern's SQLite DB",
    )
    parser.add_argument("--force", action="store_true", help="Re-download clips even if cached")
    parser.add_argument("--dry-run", action="store_true", help="Print detected windows and exit")
    args = parser.parse_args()

    out_path = Path(args.out).expanduser().resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cache_dir = (
        Path(args.cache_dir).expanduser().resolve()
        if args.cache_dir
        else out_path.parent / f"{out_path.stem}_clips"
    )

    lectures = load_lectures(Path(args.db).expanduser(), args.course)
    if not lectures:
        sys.exit(f"No lecture recordings found for course slug '{args.course}'")

    clips: list[dict] = []
    if args.manifest:
        manifest_items = json.loads(Path(args.manifest).expanduser().read_text())
        for item in manifest_items:
            num = int(item["lecture"])
            if num not in lectures:
                print(f"Warning: lecture {num} not in DB, skipping", file=sys.stderr)
                continue
            clips.append(
                {
                    "lecture": num,
                    "title": item.get("title") or f"Lecture {num:02d}",
                    "start": float(item["start"]),
                    "end": float(item["end"]),
                    "mp4URL": lectures[num]["mp4URL"],
                }
            )
    else:
        for num in sorted(lectures):
            if num == 1:
                continue
            win = detect_recap_window(lectures[num]["captions"])
            if win is None:
                continue
            clips.append(
                {
                    "lecture": num,
                    "title": f"Lecture {num:02d}",
                    "start": win[0],
                    "end": win[1],
                    "mp4URL": lectures[num]["mp4URL"],
                }
            )

    if not clips:
        sys.exit("No recap clips selected.")

    total_est = sum(c["end"] - c["start"] for c in clips)
    print(f"Selected {len(clips)} recap clips (estimated total: {fmt_ts(total_est)})")
    for c in clips:
        print(
            f"  Lec {c['lecture']:02d} ({c['title']}): "
            f"{fmt_ts(c['start'])} -> {fmt_ts(c['end'])} ({fmt_ts(c['end'] - c['start'])})"
        )

    if args.dry_run:
        return

    cache_dir.mkdir(parents=True, exist_ok=True)

    def _job(c: dict) -> tuple[int, Path]:
        clip_path = cache_dir / f"lec{c['lecture']:02d}_{int(c['start'])}_{int(c['end'])}.mp4"
        fetch_clip(c["lecture"], c["mp4URL"], c["start"], c["end"], clip_path, force=args.force)
        return (c["lecture"], clip_path)

    clip_paths: dict[int, Path] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        futs = {pool.submit(_job, c): c for c in clips}
        for fut in concurrent.futures.as_completed(futs):
            c = futs[fut]
            num, path = fut.result()
            clip_paths[num] = path
            print(f"  [ok] Lec {num:02d} -> {path.name}", flush=True)

    # Measure actual durations and build concat list + ffmetadata chapters
    concat_file = cache_dir / "concat.txt"
    meta_file = cache_dir / "chapters.ffmeta"
    chapters_txt = out_path.with_suffix(".chapters.txt")

    concat_lines: list[str] = []
    meta_lines: list[str] = [
        ";FFMETADATA1",
        f"title={escape_ffmeta(args.title)}",
        "",
    ]
    chapter_summary: list[str] = []
    chapter_entries: list[dict] = []

    cursor_ms = 0
    for c in clips:
        p = clip_paths[c["lecture"]]
        dur_ms = int(round(probe_duration(p) * 1000))
        start_ms = cursor_ms
        end_ms = cursor_ms + dur_ms
        cursor_ms = end_ms

        escaped_path = str(p).replace("'", "'\\''")
        concat_lines.append(f"file '{escaped_path}'")

        meta_lines.extend(
            [
                "[CHAPTER]",
                "TIMEBASE=1/1000",
                f"START={start_ms}",
                f"END={end_ms}",
                f"title={escape_ffmeta(c['title'])}",
                "",
            ]
        )
        chapter_summary.append(
            f"{fmt_ts(start_ms / 1000.0):>8}  {c['title']} ({fmt_ts(dur_ms / 1000.0)})"
        )
        chapter_entries.append(
            {
                "lecture": c["lecture"],
                "title": c["title"],
                "offset_sec": start_ms / 1000.0,
                "dur_sec": dur_ms / 1000.0,
                "clip_start": c["start"],
                "clip_end": c["end"],
            }
        )

    concat_file.write_text("\n".join(concat_lines) + "\n")
    meta_file.write_text("\n".join(meta_lines) + "\n")
    chapters_txt.write_text("\n".join(chapter_summary) + "\n")

    print(f"Concatenating {len(clips)} clips into {out_path}...", flush=True)
    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-loglevel",
            "error",
            "-f",
            "concat",
            "-safe",
            "0",
            "-i",
            str(concat_file),
            "-i",
            str(meta_file),
            "-map",
            "0:v",
            "-map",
            "0:a",
            "-map_metadata",
            "1",
            "-map_chapters",
            "1",
            "-movie_timescale",
            "1000",
            "-c",
            "copy",
            "-movflags",
            "+faststart",
            str(out_path),
        ],
        check=True,
    )

    final_dur = probe_duration(out_path)
    size_mb = out_path.stat().st_size / (1024 * 1024)
    print(f"Done! {out_path} ({fmt_ts(final_dur)}, {size_mb:.1f} MB)")
    print(f"Chapters: {chapters_txt}")

    if args.register_in_lectern:
        rec_id = register_in_lectern(
            db_path=Path(args.db).expanduser(),
            course_slug=args.course,
            display_name=args.title,
            out_path=out_path,
            final_dur=final_dur,
            lectures=lectures,
            chapter_entries=chapter_entries,
        )
        print(f"Registered in Lectern DB as recordingID={rec_id} under '{args.course}'")


if __name__ == "__main__":
    main()
