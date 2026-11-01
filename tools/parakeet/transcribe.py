# /// script
# requires-python = ">=3.10"
# dependencies = ["parakeet-mlx==0.5.3"]
# ///
"""Make a temporary transcript for a lecture with NVIDIA Parakeet TDT.

Usage: uv run tools/parakeet/transcribe.py <audio.m4a> <out.json>

Writes {"segments": [...]} as described in tools/parakeet/README.md. Runs
locally on Apple silicon; the model downloads on first use, then no network.
"""
import json
import os
import re
import sys
from pathlib import Path

MODEL = "mlx-community/parakeet-tdt-0.6b-v2"
# Lecture-length audio is transcribed in chunks of this many seconds.
CHUNK_SECONDS = 120


def secs(value):
    return round(float(value), 3)


def sentence_words(sentence):
    """Parakeet timestamps are per subword token, and token text doesn't
    reliably mark word starts. Take words from the sentence text and give each
    the times of the tokens covering its characters (spaces ignored)."""
    owner = []  # token index for every non-space character
    for k, tok in enumerate(sentence.tokens):
        owner += [k] * len(re.sub(r"\s", "", tok.text))
    words, pos = [], 0
    for word in sentence.text.split():
        a, b = pos, min(pos + len(word), len(owner)) - 1
        pos += len(word)
        if a > b:
            break
        t0, t1 = sentence.tokens[owner[a]], sentence.tokens[owner[b]]
        words.append({"start": secs(t0.start), "end": secs(t1.end), "word": word})
    return words


def to_segments(result):
    return [
        {
            "start": secs(s.start),
            "end": secs(s.end),
            "text": s.text.strip(),
            "words": sentence_words(s),
        }
        for s in result.sentences
    ]


def main(argv):
    if len(argv) != 2:
        print("usage: transcribe.py <audio.m4a> <out.json>", file=sys.stderr)
        return 2
    audio, out = Path(argv[0]), Path(argv[1])
    if not audio.is_file():
        print(f"error: no audio file at {audio}", file=sys.stderr)
        return 1
    try:
        from parakeet_mlx import from_pretrained

        model = from_pretrained(MODEL)
        result = model.transcribe(str(audio), chunk_duration=CHUNK_SECONDS)
        payload = {"segments": to_segments(result)}
        # Write under a temporary name so an interrupted run never leaves a
        # file that looks like a finished transcript.
        partial = out.with_name(out.name + ".partial")
        partial.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
        os.replace(partial, out)
    except Exception as e:
        print(f"error: transcription failed: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
