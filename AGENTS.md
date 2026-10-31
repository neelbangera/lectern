# Notes for agents and contributors

## Start here

New session? Read [docs/HANDOFF.md](docs/HANDOFF.md) first. It has the
owner's goals, decisions made so far, open questions, and the state of the
transcription benchmark.

## Browser: Brave only

The owner uses **Brave**, never Google Chrome. Use `brave://extensions` and the
Brave profile at
`~/Library/Application Support/BraveSoftware/Brave-Browser/` when debugging,
testing Google sign-in, or writing setup steps.

## Media stays out of git

Lecture videos, audio, slide images, and transcripts are personal study copies.
Never commit them, and never commit URLs for specific recordings. Keep test
media in an ignored folder or a temporary directory.

## Course material: read only

Slides and Leccap transcripts live in `~/Documents/lecture-transcripts` (the
owner's private `lecture-transcripts` repository). Read from it, `git pull`
first, and never commit, push, or edit files there. Generated context goes in
Lectern's ignored `media/` folder.

## Related project

The Leccap browser side lives in `../lecture-transcripts-extension`. Reuse its
parsing and uploader code rather than rewriting it. Leccap findings are in
`docs/LECCAP_NOTES.md`; update that file when you learn something new about
Leccap.
