# ToolChecks

Launch checks for the command-line tools that background jobs call.

## Files

| File | Contents |
| --- | --- |
| `ToolCheck.swift` | `ToolCheck`: finds each tool with an injected lookup and reports the missing ones, split into required and optional |

## Tools checked

- Required: none (audio extraction uses native macOS AVFoundation/`afconvert`, and `uv` is auto-installed on first transcription).
- Optional: `git` (for the optional GitHub library mirror) and `soffice` (LibreOffice, for `.pptx` slide conversion). Missing optional tools never show a launch banner.

## Lookup

`ToolCheck.systemLookup()` searches the process PATH, then `/opt/homebrew/bin`, `/usr/local/bin`, and `~/.local/bin` (where uv installs itself), the same folders the jobs search, because GUI apps get a short PATH. Tests pass a fake lookup and never depend on the Mac's tools.

## Doesn't own

Showing the result in the UI, and running the tools. `AppModel` runs the check at
launch and shows the missing-tool banner (see `Sources/LecternApp/README.md`).
