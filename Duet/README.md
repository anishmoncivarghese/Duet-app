# Duet

Native iOS app for couples — shared chores, meal planning, shopping, and (in v2) relational modules. See `../Duet_PRD.docx` for the full product requirements, `../docs/v1-roadmap.md` for sub-project ordering, and `../docs/superpowers/specs/` for active design specs.

## Developing

- Open `Duet.xcodeproj` in Xcode 16+.
- iOS 26 minimum; full feature set requires iPhone 15 Pro+ (for Apple Intelligence / Foundation Models).
- Tests: `./Scripts/test.sh` or Xcode ⌘U.
- Lint: `swiftlint` (runs automatically as a Build Phase).
