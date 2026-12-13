# transcription

Python reference implementation of the free transcript fixes, written during
the benchmark. Lectern's Swift code (`Sources/LecternTranscripts`) ports
these with the same behavior. Until then, these scripts are the source of
truth. See `docs/TRANSCRIPTION.md`.

| Script | Does |
| --- | --- |
| `context.py` | Builds a course's vocabulary from its slide PDFs: `glossary.txt`, `lectures/<NNN>.txt`, `names.txt`, and an empty `corrections.tsv` if missing |
| `fix_transcript.py` | Cleans a Leccap transcript: repeat filter, vocabulary check, owner corrections. Writes the cleaned transcript and a list of every change |

Run (self-contained `uv` scripts, no venv needed):

```text
uv run transcription/context.py demo301
uv run transcription/fix_transcript.py demo301 1
uv run transcription/fix_transcript.py "TEST 101" 1 --input FILE --context DIR --out FILE --changes FILE
```

Inputs are read from `~/Documents/lecture-transcripts` (read only). Outputs
go to `~/Documents/lectern/media/courses/<course>/` (git-ignored). These
paths change to the Lectern library once the app exists.

`fix_transcript.py`'s `--input`, `--context`, `--out`, and `--changes` flags
point it at any files. The cleanup fixture in `Tests/Fixtures` uses them. Left
out, they default to the course folders above.
