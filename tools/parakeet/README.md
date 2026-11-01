# parakeet

Small Python helper that makes Lectern's **temporary transcript** for a new
lecture, before Leccap publishes its own (a few hours later). See
`docs/TRANSCRIPTION.md`.

## Planned interface

```text
uv run tools/parakeet/transcribe.py <audio.m4a> <out.json>
```

- Self-contained `uv` script (inline dependencies: `parakeet-mlx`), model
  `mlx-community/parakeet-tdt-0.6b-v2`.
- Output JSON: `{"segments": [{"start": s, "end": s, "text": "...",
  "words": [{"start": s, "end": s, "word": "..."}]}]}`.
- Runs locally on Apple silicon at about 40× real time (about 2 minutes per
  83-minute lecture). No network after the first model download.
- Exit code 0 on success; errors on stderr. The app enforces a timeout.

## Notes

- The benchmark's engine script (`media/benchmark/eng_parakeet.py`) is the
  starting point; it had a timestamp bug that was fixed there.
- A native Swift/MLX port could replace this later. Not in v1.
