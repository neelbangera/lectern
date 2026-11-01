# /// script
# requires-python = ">=3.12"
# dependencies = ["pymupdf", "wordfreq"]
# ///
"""Regenerates the Python side of Tests/Fixtures/vocabulary. Run from the repo root:

    uv run Tests/Fixtures/vocabulary/export_python.py

For each course it writes <course>/slides/*.pdf from the Markdown decks (one
PDF page per "## Slide N" section, same text) and checks the PDF reads back
the same. It then runs transcription/context.py, unmodified, on those PDFs,
which writes <course>/context/. It also writes zipf-en.tsv: the wordfreq value
of every word context.py looked up, which the Swift tests use in place of
wordfreq. Everything here is made up.
"""
import importlib.util
import re
from importlib.metadata import version
from pathlib import Path

import pymupdf

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
COURSES = ["test101", "test202"]
HEADING = re.compile(r"## Slide \d+")


def load_context():
    spec = importlib.util.spec_from_file_location("context", REPO / "transcription" / "context.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def pages_of(markdown):
    pages = []
    for line in markdown.splitlines():
        if HEADING.fullmatch(line.strip()):
            pages.append([])
        elif line.strip():
            pages[-1].append(line.strip())
    return pages


def write_pdf(pages, path):
    doc = pymupdf.open()
    for lines in pages:
        page = doc.new_page(width=1200, height=792)
        for i, line in enumerate(lines):
            # korea-s is a built-in font that reads "•", "’" and "–" back unchanged.
            # The Latin base fonts and china-s turn "•" into "·" and clip long lines.
            page.insert_text((72, 90 + 16 * i), line, fontsize=11, fontname="korea-s")
    doc.save(path)
    doc.close()


def read_back(path):
    with pymupdf.open(path) as doc:
        return [[line.strip() for line in page.get_text().splitlines() if line.strip()] for page in doc]


def main():
    context = load_context()
    recorded = {}
    real_zipf = context.zipf_frequency

    def recording_zipf(word, lang):
        recorded[word] = real_zipf(word, lang)
        return recorded[word]

    context.zipf_frequency = recording_zipf
    context.SRC = HERE
    context.OUT = HERE

    for course in COURSES:
        for deck in sorted((HERE / course / "slides").glob("*.md")):
            pdf = deck.with_suffix(".pdf")
            pages = pages_of(deck.read_text(encoding="utf-8"))
            write_pdf(pages, pdf)
            if read_back(pdf) != pages:
                raise SystemExit(f"{pdf.name}: the PDF text does not read back as the Markdown")

    for course in COURSES:
        context.main(course)

    lines = [f"# word\tzipf_frequency(word, 'en') from wordfreq {version('wordfreq')}"]
    lines += [f"{word}\t{value!r}" for word, value in sorted(recorded.items())]
    (HERE / "zipf-en.tsv").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"zipf-en.tsv: {len(recorded)} words")


if __name__ == "__main__":
    main()
