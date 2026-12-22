# What's new in LangFix

**This file decides the version number** (rules: `C:\YairSahar_Business\Claude\docs\app-versioning.md`).
The version lives in one place, the `LangFixVersion` line at the top of `LangFix.ahk`, and is shown in the
tray tooltip and the first line of the tray menu. Before zipping a distribution run `tools\bump-version.ps1`;
it reads the top `## x.y.z` heading here: one step up from the current version is the release being cut
(`## 1.1.0` cuts a minor); the same version with code changed since it shipped gets an automatic PATCH entry
("No notes were written"); nothing changed and the number stays. Write the entry first, then release.
Every release is committed (release files only), tagged `v<x.y.z>`, and the tag pushed.

---

## 1.0.1

*Released 22/12/2026 · 4002d70*

A word that starts with w or q, typed on the Hebrew layout, is now fixed whole: 'יקמ becomes when, not 'hen.
The same for a Hebrew word that starts with ת, typed on the English layout.

## 1.0.0

LangFix now has a version number. Hover the tray icon, or open its menu, and the first line says
`LangFix v1.0.0`, so you can tell which build is running.

It fixes Hebrew/English text typed in the wrong keyboard layout (Ctrl+Alt+L), un-reverses Hebrew copied from
consoles, and undoes a fix with Ctrl+Z (redo with Ctrl+Y).
