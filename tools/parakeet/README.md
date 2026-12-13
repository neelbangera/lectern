# parakeet

Small Python helper that makes Lectern's **temporary transcript** for a new
lecture, before Leccap publishes its own (a few hours later). See
`docs/TRANSCRIPTION.md`.

## Files

- `transcribe.py`: the helper (T-18). Self-contained `uv` script with inline
  dependencies, pinned to `parakeet-mlx==0.5.3`, the version the benchmark used.

## Interface

```text
uv run tools/parakeet/transcribe.py <audio.m4a> <out.json>
```

- Model `mlx-community/parakeet-tdt-0.6b-v2`, transcribed in 120 s chunks.
- Audio decoding uses macOS's built-in `/usr/bin/afconvert` so `ffmpeg` is not required.
- Output JSON: `{"segments": [{"start": s, "end": s, "text": "...",
  "words": [{"start": s, "end": s, "word": "..."}]}]}`. Times are seconds,
  rounded to milliseconds.
- Runs locally on Apple silicon. No network after the first model download.
- Exit code 0 on success. Exit 1 on failure with one line on stderr, and 2 on
  bad arguments. The output is written to `<out.json>.partial` and renamed on
  success, so an interrupted run never leaves a file that looks complete.

## Notes

- Started from the benchmark's engine script (`media/benchmark/eng_parakeet.py`,
  git-ignored, so it exists only in the main checkout). The word-timing logic
  in `sentence_words` came from that script, which had a timestamp bug that was
  fixed there.
- A native Swift/MLX port could replace this later. Not in v1.
