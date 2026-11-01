# /// script
# requires-python = ">=3.12"
# dependencies = ["pymupdf", "wordfreq", "rapidfuzz"]
# ///
"""Clean up a Leccap transcript with free, local fixes. No model, no network.

1. Repeat filter: Leccap sometimes loops on a phrase, mostly during breaks
   and before class ("It's like, I don't know." twelve times). A phrase of
   3+ words repeated 3+ times in a row, or of 1-2 words repeated 5+ times,
   is cut to one copy. Normal repetition ("we try, we try") is kept.
2. Vocabulary check: near-miss spellings of course terms from the slides
   are corrected ("MangoDB" -> "MongoDB", "Al-Momani" -> "Almomani"). See
   correct() for the guards against over-correcting ordinary words.

Reads   ~/Documents/lecture-transcripts/<course>/timestamped/<NNN>.md (read only)
Writes  ~/Documents/lectern/media/courses/<course>/transcripts/<NNN>.md
        and <NNN>.changes.txt listing every change.

Usage: uv run transcription/fix_transcript.py eecs484 1
       uv run transcription/fix_transcript.py "TEST 101" 1 --input FILE
           --context DIR --out FILE --changes FILE
       (the last form reads and writes any files; the test fixture uses it)
"""
import argparse, re
from pathlib import Path

from rapidfuzz import fuzz, process
from wordfreq import zipf_frequency

SRC = Path.home() / "Documents/lecture-transcripts"
OUT = Path.home() / "Documents/lectern/media/courses"
ROW = re.compile(r"^\[((?:\d+:)?\d+:\d+)\]\s*(.*)$")


def read_rows(path):
    rows = []
    for line in path.read_text().splitlines():
        m = ROW.match(line)
        if m:
            rows.append([m.group(1), m.group(2)])
    return rows


# --- 1. Repeat filter -------------------------------------------------------

MAX_PHRASE = 12


def norm(word):
    return re.sub(r"[^a-z0-9']", "", word.lower())


def drop_repeats(rows, log):
    """Cut looping phrases to one copy. Works on the word stream across row
    boundaries, since Leccap splits a looping phrase over several rows."""
    words = [(r, w) for r, (_, text) in enumerate(rows) for w in text.split()]
    keys = [norm(w) for _, w in words]
    keep = [True] * len(words)
    i = 0
    while i < len(words):
        for size in range(MAX_PHRASE, 0, -1):
            phrase = keys[i:i + size]
            if len(phrase) < size or not all(phrase):
                continue
            count = 1
            while keys[i + count * size:i + (count + 1) * size] == phrase:
                count += 1
            if count >= (3 if size >= 3 else 5):
                end = i + count * size
                for k in range(i + size, end):
                    keep[k] = False
                text = " ".join(w for _, w in words[i:i + size])
                log.append(f"[{rows[words[i][0]][0]}] repeat x{count} cut to one: {text}")
                i = end
                break
        else:
            i += 1
    out = [[ts, []] for ts, _ in rows]
    for (r, w), k in zip(words, keep):
        if k:
            out[r][1].append(w)
    return [[ts, " ".join(ws)] for ts, ws in out if ws]


# --- 2. Vocabulary check ----------------------------------------------------

CUTOFF = 85          # % letter similarity needed to count as a near miss
MIN_LEN = 5          # ignore terms shorter than this (letters only)
NONWORD = 2.0        # zipf frequency below which a word isn't real English
EVERYDAY = 3.5       # spans made only of words this common are left alone
FUNCTION = 5.5       # "the", "of", "is": a span may not start or end on one
RARE = 2.5           # course-wide glossary words this rare are added
WORD = re.compile(r"[A-Za-z0-9][A-Za-z0-9'+\-]*")


def collapse(s):
    return re.sub(r"[^a-z0-9]", "", s.lower().replace("+", "plus"))


def load_terms(ctx, lecture):
    lec = ctx / "lectures" / f"{lecture:03d}.txt"
    terms = lec.read_text().splitlines() if lec.exists() else []
    terms += (ctx / "names.txt").read_text().splitlines()[:80]
    # Instructors mention other lectures' topics (MongoDB in lecture 1).
    terms += [t for t in (ctx / "glossary.txt").read_text().splitlines()
              if " " not in t and zipf_frequency(t.lower(), "en") < RARE]
    index = {}
    for t in terms:
        c = collapse(t)
        if len(c) >= MIN_LEN and c not in index:
            index[c] = t
    corrections = []
    tsv = ctx / "corrections.tsv"
    for line in tsv.read_text().splitlines() if tsv.exists() else []:
        if "\t" in line and not line.startswith("#"):
            heard, right = line.split("\t", 1)
            corrections.append((re.compile(rf"\b{re.escape(heard)}\b", re.I), right))
    return index, corrections


def acceptable(words, term):
    """Guards: several words may only merge into one name or product
    ("Mango DB" -> "MongoDB"); a real word is never swapped for another real
    word ("level or" -> "Levels of" is refused); words are never added."""
    tw = term.split()
    if len(tw) < len(words):
        return len(tw) == 1 and term[0].isupper()
    if len(tw) == len(words):
        diffs = [(a, b.lower()) for a, b in zip(words, tw) if a != b.lower()]
        return not all(zipf_frequency(a, "en") >= NONWORD and zipf_frequency(b, "en") >= NONWORD
                       for a, b in diffs)
    return False


def correct(text, index, corrections, log, ts):
    for pat, right in corrections:
        if pat.search(text):
            log.append(f"[{ts}] corrections.tsv: {pat.pattern} -> {right}")
            text = pat.sub(right, text)
    toks = list(WORD.finditer(text))
    out, pos, i = [], 0, 0
    while i < len(toks):
        for n in (3, 2, 1):
            span = toks[i:i + n]
            if len(span) < n:
                continue
            raw = text[span[0].start():span[-1].end()]
            c = collapse(raw)
            if len(c) < MIN_LEN or c in index or re.search(r"[.,;:?!]", raw):
                continue
            words = [t.group().lower() for t in span]
            if n > 1 and any(zipf_frequency(w, "en") >= FUNCTION for w in (words[0], words[-1])):
                continue
            if n == 1 and zipf_frequency(words[0], "en") >= NONWORD:
                continue
            if all(zipf_frequency(w, "en") >= EVERYDAY for w in words):
                continue
            m = process.extractOne(c, index.keys(), scorer=fuzz.ratio, score_cutoff=CUTOFF)
            if not m or m[0] in c or c in m[0] or not acceptable(words, index[m[0]]):
                continue
            term = index[m[0]]
            log.append(f"[{ts}] {raw} -> {term}")
            out.append(text[pos:span[0].start()] + term)
            pos, i = span[-1].end(), i + n
            break
        else:
            i += 1
    out.append(text[pos:])
    return "".join(out)


def main(course, lecture, src=None, ctx=None, out=None, changes=None):
    """Any path left as None defaults to the course's folder in the library."""
    dst = OUT / course / "transcripts"
    src = src or SRC / course / "timestamped" / f"{lecture:03d}.md"
    if ctx is None:
        ctx = OUT / course / "context"
        if not (ctx / "glossary.txt").exists():
            import context
            context.main(course)
    out = out or dst / f"{lecture:03d}.md"
    changes = changes or dst / f"{lecture:03d}.changes.txt"
    rows = read_rows(src)
    log = []
    rows = drop_repeats(rows, log)
    index, corrections = load_terms(ctx, lecture)
    rows = [[ts, correct(text, index, corrections, log, ts)] for ts, text in rows]
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(
        "## Timestamped transcript (Leccap, with Lectern's fixes)\n\n"
        + "\n".join(f"[{ts}] {text}" for ts, text in rows) + "\n")
    changes.write_text("\n".join(log) + "\n")
    print(f"{course} {lecture:03d}: {len(log)} changes -> {out}")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description="Clean a Leccap transcript with free, local fixes.")
    p.add_argument("course")
    p.add_argument("lecture", type=int)
    p.add_argument("--input", type=Path, help="timestamped transcript to read")
    p.add_argument("--context", type=Path, help="folder with glossary.txt, names.txt, corrections.tsv")
    p.add_argument("--out", type=Path, help="cleaned transcript to write")
    p.add_argument("--changes", type=Path, help="change list to write")
    a = p.parse_args()
    main(a.course, a.lecture, a.input, a.context, a.out, a.changes)
