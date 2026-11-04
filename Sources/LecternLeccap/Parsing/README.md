# Parsing

Pure functions that turn Leccap and Canvas responses into values. **No
network, no I/O, no UI:** the caller fetches the bytes (inside the hidden
WebView, see [../README.md](../README.md)) and passes them in. Malformed input
throws (`LeccapParseError` or a `DecodingError`) instead of returning empty
results, so an expired session can't look like "no courses."

| File | Parses |
| --- | --- |
| `CanvasParsing.swift` | course list (`CanvasCourse`), course tabs (path of the "Lecture Recordings" tool) |
| `SitePageParsing.swift` | site page title and `var recordings = [...]` (`SiteRecording`) |
| `ProductParsing.swift` | product API response → `PlaybackInfo` (MP4 URL, layout, slide times, whiteboard and its `showWhiteboard` default, captions) |
| `SessionParsing.swift` | session expiry: Okta final host or an Okta sign-in body |
| `LeccapParseError.swift` | errors for shapes the decoder can't describe |

The facts behind each shape are in `docs/LECCAP_NOTES.md` ("Leccap API").
Test inputs are the synthetic files in `Tests/Fixtures/`.
