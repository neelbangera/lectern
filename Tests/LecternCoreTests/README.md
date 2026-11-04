# LecternCoreTests

Unit tests for `LecternCore`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| `ModelCodingTests.swift` | JSON round trip for every model in `Sources/LecternCore/Models/`, a `PlaybackInfo` cache written before `showWhiteboard` reading as shown, the one-string `DiscussionChoice` form, and a Detroit-time `Recording` start |
| `SlideDeckNameTests.swift` | `SlideDeckName` on instructor deck names: lecture numbers and ranges, stems, and names that aren't recognized |
| `RectTests.swift` | `Rect.normalized(in:)` scaling, and nil for an empty frame |
| `RecordingNamingTests.swift` | `RecordingNaming`: both site-page answer keys, deck topics, renames, subtitles, and `fileUnder` formats |
| `SectionRulesTests.swift` | `SectionRules`: discussion sections and choice flag from both site-page answer keys, usual weekday and start, the choice filter, new sections |
| `SitePageFixtures.swift` | `fixtureURL` and `sitePageRecordings`: loads a site page fixture, shared by the naming and section tests |
| `LecternCoreTests.swift` | smoke test that the target builds |

Test data is made up (`example.invalid` URLs, `FAKE-` ids, `Example` titles).
