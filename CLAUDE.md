# LangFix (KeyboardFix) — instructions for a session working here

AutoHotkey v2 tool. **Never run `LangFix.ahk`, the e2e tests, or anything that sends input** unless Yair has said go
(his keyboard must never be taken). Pure edits and `tests/check-globals.ps1`-style static checks are fine.

- **Versions:** LangFix follows C:\YairSahar_Business\Claude\docs\app-versioning.md — PATCH is automatic; a new feature writes `## x.y.0` at the top of CHANGELOG.md first.
- The version is the `LangFixVersion := "x.y.z"` constant in `LangFix.ahk` (source of truth). Run `tools\bump-version.ps1` (`-DryRun` to preview) before zipping `dist/LangFix.zip`; the zips are made by hand, so put `tools\bump-version.ps1 -Name` in the zip name. `dist/LangFix/LangFix.ahk` and `dist/LangFix-mail` are copies of the source: refresh them from `LangFix.ahk` when you cut a distribution.
