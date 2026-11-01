# Sections

Discussion-section rules for a course's recordings: each section's usual
weekday and time, whether the owner must pick one, sections added since the
owner was asked, and which recordings a discussion choice keeps. **Pure:** no
I/O, no UI. It reads `Recording` (start, kind, section, junk) and
`NamedRecording` (kind, section, junk), and returns `CourseSection` values, so
it's tested without Leccap.

| File | Types |
| --- | --- |
| `SectionRules.swift` | `SectionRules`: `sections(in:timeZone:)`, `needsSectionChoice(_:)`, `newSections(_:offered:)`, `visibleRecordings(_:choice:)` |

## Rules

- **Usual sections:** each discussion section, with the most common weekday
  and local start among its non-junk recordings. A tie goes to the earlier
  meeting. Local times use America/Detroit unless a time zone is passed in.
- **Needs a choice:** more than one discussion section.
- **New sections:** sections whose number wasn't in the list the owner was
  offered. Numbers are compared alone, so a changed time isn't a new section.
- **Visible recordings:** junk never; lectures always; discussions for `all`,
  for the chosen section only, or for `none`. Input order is kept.

## Not done yet

- **Lecture sections.** The answer keys also list the lecture section
  (`Tue/Thu 4:29 PM`, `Mon/Wed 10:30 AM`) with a `kind`. `CourseSection` holds
  one usual weekday and no kind, so `sections(in:)` returns discussions only.
  Storing lectures needs `Models/Course.swift` to change.

## Tests

[SectionRulesTests.swift](../../../../Tests/LecternCoreTests/SectionRulesTests.swift):
discussion blocks and the choice flag from both site-page answer keys, the
most common weekday and time (with ties and junk), the choice filter for all,
none, and a section, and new sections.
