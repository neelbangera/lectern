# /// script
# requires-python = ">=3.12"
# dependencies = ["pymupdf", "wordfreq"]
# ///
"""Build per-course transcription context from slide PDFs.

Reads ~/Documents/lecture-transcripts/<course>/slides/*.pdf (read only) and
writes ~/Documents/lectern/media/courses/<course>/context/:
  glossary.txt         course-wide terms, ranked, one per line
  lectures/<NNN>.txt   terms from the deck(s) covering lecture NNN, ranked
  names.txt            capitalized names found in the slides (edit by hand)
  corrections.tsv      created empty if missing; never overwritten

Usage: uv run transcription/context.py eecs484
"""
import re, sys
from collections import Counter, defaultdict
from pathlib import Path

import pymupdf
from wordfreq import zipf_frequency

SRC = Path.home() / "Documents/lecture-transcripts"
OUT = Path.home() / "Documents/lectern/media/courses"

# Words that look technical in slides but are just slide furniture.
STOP = {"cont", "eecs", "e.g", "i.e", "etc", "slide", "page", "summary",
        "example", "examples", "knowledge", "check", "question", "questions"}
COMMON = 4.2  # zipf frequency above which a plain lowercase word is "everyday"
# Lowercase key -> Counter of surface forms seen mid-line (line-initial
# capitals are just bullet style, so they only count as a fallback).
SURFACE, SURFACE_INITIAL = defaultdict(Counter), defaultdict(Counter)
TOKEN = r"[A-Za-z][A-Za-z0-9_+\-']*[A-Za-z0-9+]|[A-Za-z]"


def pages(pdf):
    with pymupdf.open(pdf) as d:
        for p in d:
            yield p.get_text().replace("\u2019", "'").replace("\u2018", "'")


def clean_lines(text, course_code):
    for line in text.splitlines():
        line = line.strip(" •▪✧-–|\t")
        if not line or re.fullmatch(r"\d+|[.\W]+|" + course_code, line, re.I):
            continue
        yield line


def is_code(tok):
    return "_" in tok or re.search(r"[a-z][A-Z]", tok) or tok.endswith("+")


def is_acronym(tok):
    if re.fullmatch(r"[A-Z][A-Z0-9+]{1,7}s?", tok) is None:
        return False
    return zipf_frequency(tok.lower(), "en") < 4.5 or tok in KEEP_ACRONYMS


KEEP_ACRONYMS = {"SQL", "ER", "DB", "ID", "IO", "OS"}


def is_term(tok):
    return is_acronym(tok) or is_code(tok) or distinctive(tok)


def distinctive(word):
    w = word.lower().strip("'")
    if len(w) < 3 or w in STOP:
        return False
    return zipf_frequency(w, "en") < COMMON


def terms_in(text, course_code):
    """Return Counter of candidate terms (single tokens and 2-4 word phrases)."""
    found = Counter()
    for line in clean_lines(text, course_code):
        if re.search(r"\w+:\s*(string|integer|int|real|char)", line):
            continue  # schema signature like "Students(sid:string, ...)"
        toks = re.findall(TOKEN, line)
        for i, t in enumerate(toks):
            if t.lower() in STOP:
                continue
            if is_acronym(t) or is_code(t):
                found[t] += 1
            elif distinctive(t):
                found[t.lower()] += 1
                (SURFACE_INITIAL if i == 0 else SURFACE)[t.lower()][t] += 1
        # Phrases: keep n-grams whose words are all non-trivial and at least
        # one word is distinctive, an acronym, or code-like.
        # Split on commas/colons/parens first so lists like "C, Java, Python"
        # and schema signatures don't turn into fake phrases.
        for part in re.split(r"[,:;()\[\]=/]", line):
            ptoks = re.findall(TOKEN, part)
            found.update(phrases(ptoks))
    return found


def phrases(toks):
    out = Counter()
    low = [t.lower() for t in toks]
    for n in (2, 3):
        for i in range(len(toks) - n + 1):
            gram = toks[i:i + n]
            if any(zipf_frequency(w, "en") > 5.6 for w in (low[i], low[i + n - 1])):
                continue  # starts or ends with "the", "of", "a", "is" ...
            if any(w in STOP or w.isdigit() for w in low[i:i + n]):
                continue
            if any(is_term(g) for g in gram):
                key = " ".join(low[i:i + n])
                out[key] += 1
                (SURFACE_INITIAL if i == 0 else SURFACE)[key][" ".join(gram)] += 1
    return out


def names_in(text, course_code):
    names = Counter()
    for line in clean_lines(text, course_code):
        for m in re.finditer(r"\b([A-Z][a-z]+(?:\s+[A-Z][a-z]+)+)", line):
            names[m.group(1)] += 1
    return names


def display(term):
    """Most common way the slides write a term, e.g. "Java", "conceptual schema"."""
    for forms in (SURFACE.get(term), SURFACE_INITIAL.get(term)):
        if forms:
            best = forms.most_common(1)[0][0]
            if not SURFACE.get(term) and best.lower() != best and " " not in best:
                return best if best[1:].lower() != best[1:] else term  # "Relational" -> "relational"
            return best
    return term


def without_overlap(terms):
    """Drop a term when every word in it already appears in an earlier term,
    e.g. "coe honor" after "coe honor code", or "schemas" after "schema"."""
    seen, out = set(), []
    for t in terms:
        words = {w.lower().rstrip("s") for w in t.split()}
        if words <= seen:
            continue
        seen |= words
        out.append(t)
    return out


def deck_lectures(pdf):
    m = re.match(r"(\d{3})(?:-(\d{3}))?-", pdf.name)
    if not m:
        return []
    a, b = int(m.group(1)), int(m.group(2) or m.group(1))
    return list(range(a, b + 1))


def rank(counter, min_count=1, limit=None):
    items = [(t, c) for t, c in counter.items() if c >= min_count]
    # Drop phrases fully contained in a more frequent longer phrase? Keep simple:
    # sort by count, then prefer longer terms, then alphabetically.
    items.sort(key=lambda x: (-x[1], -len(x[0].split()), x[0]))
    return [t for t, _ in items][:limit]


def main(course):
    code = re.sub(r"([a-z]+)(\d+)", r"\1 \2", course).upper()
    slides = SRC / course / "slides"
    out = OUT / course / "context"
    (out / "lectures").mkdir(parents=True, exist_ok=True)

    course_terms, course_names, decks_per_term = Counter(), Counter(), Counter()
    per_lecture, all_text = {}, ""
    for pdf in sorted(slides.rglob("*.pdf")):
        text = "\n".join(pages(pdf))
        all_text += text + "\n"
        found = terms_in(text, code)
        course_terms.update(found)
        decks_per_term.update(found.keys())
        course_names.update(names_in(text, code))
        for n in deck_lectures(pdf):
            per_lecture.setdefault(n, Counter()).update(found)

    # Course glossary: terms seen at least twice, ranked by spread across
    # decks first (course-wide vocabulary), then by count.
    gl = [t for t, c in course_terms.items() if c >= 2]
    gl.sort(key=lambda t: (-decks_per_term[t], -course_terms[t], t))
    (out / "glossary.txt").write_text("\n".join(display(t) for t in gl) + "\n")

    for n, c in per_lecture.items():
        keep = Counter({t: k for t, k in c.items() if " " not in t or k >= 2})
        terms = without_overlap([display(t) for t in rank(keep)])
        (out / "lectures" / f"{n:03d}.txt").write_text("\n".join(terms) + "\n")

    prose = re.sub(r"\S+@\S+|\S+\.(?:io|com|edu|org)\S*", " ", all_text)  # emails, URLs
    lowercase_words = set(re.findall(r"\b[a-z][a-z]+\b", prose))
    names = [n for n in rank(course_names)
             if not any(w.lower() in lowercase_words for w in n.split())]
    (out / "names.txt").write_text("\n".join(names) + "\n")
    corr = out / "corrections.tsv"
    if not corr.exists():
        corr.write_text("# heard\tcorrect\n")
    print(f"{course}: {len(gl)} glossary terms, {len(per_lecture)} lectures, "
          f"{len(course_names)} names -> {out}")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "eecs484")
