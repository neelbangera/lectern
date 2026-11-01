# LecternTranscripts

Produces the transcripts Lectern shows and publishes. Decision and
background: `docs/TRANSCRIPTION.md`. Plan: IMPLEMENTATION_PLAN.md §7.

## Owns

- **Final transcripts** from Leccap's captions (`PlaybackInfo.captions`),
  available a few hours after each lecture.
- **Temporary transcripts** until then: runs the Parakeet helper
  (`tools/parakeet/`, `uv run`, model `parakeet-tdt-0.6b-v2`) as a subprocess
  on the lecture's audio, with a timeout, and reads its JSON segments.
- **Cleanup pipeline** (Swift port of `transcription/fix_transcript.py`,
  same behavior):
  1. repeat filter, in `Cleanup/RepeatFilter.swift` (3+ word phrase repeated
     3+ times in a row, or 1–2 words 5+ times → one copy),
  2. vocabulary check against the course glossary, with guards against
     changing ordinary words,
  3. owner corrections from `corrections.tsv`.
  Returns cleaned segments and a change log. Entry point:
  `TranscriptCleanup.clean(_:context:)`; files are in [Cleanup/](Cleanup/README.md).
- **Bundled word frequencies** in [Resources/](Resources/README.md):
  `WordFrequency.englishZipf()` loads wordfreq's English Zipf values (words at
  2.0 or more) for the cleanup and the vocabulary builder. The data is CC BY-SA
  4.0, with attribution in that README.
- **Vocabulary builder** (Swift port of `transcription/context.py`): ranks
  distinctive terms, acronyms, and names from slide text into
  `glossary.txt`, per-lecture term lists, and `names.txt`. Never overwrites
  `corrections.tsv`. Code is in [Vocabulary/](Vocabulary/README.md).

## Never

Call Claude, cloud transcription, or any network service.

## Tests

`Tests/LecternTranscriptsTests`: repeat filter cases, vocabulary guards,
corrections, and parity with the Python scripts on synthetic input.
