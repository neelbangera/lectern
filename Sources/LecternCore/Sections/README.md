# Sections

Section rules for a course's recordings: each section's usual weekdays and
time, whether the owner must pick a discussion, discussions added since the
owner was asked, and which recordings a discussion choice keeps. **Pure:** no
I/O, no UI. It reads `Recording` (start, kind, section, junk) and
`NamedRecording` (kind, section, junk), and returns `CourseSection` values, so
it's tested without Leccap.

| File | Types |
| --- | --- |
| `SectionRules.swift` | `SectionRules`: `sections(in:timeZone:)`, `needsSectionChoice(_:)`, `newSections(_:offered:)`, `visibleRecordings(_:choice:)` |

## Rules

- **Usual sections:** each lecture and discussion section, from its non-junk
  recordings. A weekday is usual when it comes up more than half as often as
  the most common one (`Tue/Thu`, but not a one-off makeup). The start is the
  most common one, with a tie going to the earlier meeting. Local times use
  America/Detroit unless a time zone is passed in.
- **Needs a choice:** more than one discussion section.
- **New sections:** discussion sections whose number wasn't in the list the
  owner was offered. Numbers are compared alone, so a changed time isn't a new
  section.
- **Visible recordings:** junk never; lectures always; discussions for `all`,
  for the chosen section only, or for `none`. Input order is kept.

## Tests

[SectionRulesTests.swift](../../../../Tests/LecternCoreTests/SectionRulesTests.swift):
the sections and choice flag from both site-page answer keys, the most common
weekdays and time (with ties and junk), the choice filter for all, none, and a
section, and new sections.
