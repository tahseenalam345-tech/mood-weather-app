# extra/ — removed code, kept safe (v1.18.0)

Nothing here is compiled: `extra/` sits outside `lib/` and is not
referenced by `pubspec.yaml`. It holds byte-complete copies of
everything removed in the v1.18.0 surgery (13 Dec 2026), so any
piece can be restored without digging through git history.

Restore point for the whole app: commit
`d15156010ca53ddec1713b76be95d26860dde03c` (v1.15.1+1) — the
full-featured app before this surgery. v1.18.0 was built by
restoring that commit over the basic v1.17.0 (54d52606) and then
applying ONLY the removals below.

## What was removed in v1.18.0

1. **Settings page** — tab + page gone. Bottom nav is now
   Home / Weather / Log / Report (4 tabs). Sign-out moved to an
   app-bar corner icon (`Icons.logout`, signed-in only, same
   confirmation dialog, signs out to guest in-app, login gate
   NOT re-shown). Code defaults: temperature °C, ambient volume
   0.35 — stored Hive values may remain but are unread.
   Features whose controls lived in Settings keep running at
   their configured/default state: App Lock (as previously
   configured), daily reminder (default 8:30 PM, offered by the
   first-run setup sheet), home-widget sync (on), Music/Tilawat
   choice (as picked in onboarding; tracks still playable from
   Audio Studio).
2. **Wallpaper sync** — removed entirely: no wallpaper applied
   on launch, mood change, or setup; setup-sheet wallpaper item
   removed; profile wallpaper keys/getters removed (stored
   values ignored).
3. **Voice notes in Log** — entry-sheet recorder, log-card voice
   row and player removed; audio-coordinator voice ducking
   removed. Existing entries' stored voice fields
   (`voice`/`voiceSec` in `mood_log_service.dart`) still parse
   gracefully and survive edits/deletes-undo untouched.
4. **Report simplified** — kept as its own tab with ONLY the
   mood donut/circle graph + Time-of-Day table/pattern, driven
   by the 7/30/all timeframe switcher. Removed: stat row,
   intensity trend chart, weather buckets/insights, tag
   analytics, share section, CSV export, weekly summary
   (the Home weekly-report card is untouched).
5. **Sharing everywhere** — share cards, preview sheet,
   save-to-gallery, Home share button, Report share/CSV all
   removed.

Kept: login, onboarding, Home (music/ambient/Tilawat/audio
pill/Audio Studio, breathing, Mood Rescue, eye icon, weekly
card), Weather, Log (entries/tags/note/intensity/search/
calendar/filters), App Lock, first-run setup sheet (minus
wallpaper), Quick Tour, home widget, reminders.

## Contents

- `lib/screens/settings_screen.dart` — byte-complete original
  Settings page.
- `lib/services/wallpaper_service.dart` — byte-complete original.
- `lib/services/voice_note_service.dart` — byte-complete original.
- `lib/widgets/share_card.dart`,
  `lib/widgets/share_preview_sheet.dart`,
  `lib/widgets/report_summary_card.dart` — byte-complete originals.
- `originals-full/` — byte-complete pre-surgery copies of every
  shared file modified: `lib/main.dart`,
  `lib/screens/app_shell.dart`, `lib/screens/home_screen.dart`,
  `lib/screens/log_screen.dart`,
  `lib/screens/onboarding_screen.dart`,
  `lib/screens/report_screen.dart`,
  `lib/services/audio_coordinator.dart`,
  `lib/services/user_profile_service.dart`,
  `lib/widgets/app_lock_screen.dart`,
  `lib/widgets/first_run_setup_sheet.dart`, `pubspec.yaml`.

## Removed dependencies (pubspec.yaml)

- `share_plus: ^10.0.0` (+ dev `share_plus_platform_interface: ^5.0.2`,
  `plugin_platform_interface: ^2.1.8`)
- `screenshot: ^3.0.0`
- `gal: ^2.3.0`
- `record: ^7.2.0`
- `package_info_plus: ^8.0.0`

`path_provider` was KEPT — `audio_prefix_cache_service.dart`
still uses it.

## How to restore

Full restore (back to v1.15.1): check out commit
`d15156010ca53ddec1713b76be95d26860dde03c` (or copy every file
from `originals-full/` + `extra/lib/...` back over `lib/` and
`pubspec.yaml`), then `flutter pub get`.

Single feature, e.g. Settings: copy
`extra/lib/screens/settings_screen.dart` back to
`lib/screens/`, restore `originals-full/lib/screens/app_shell.dart`
(or re-add the tab + nav item + handlers by hand), re-add the
removed deps above to `pubspec.yaml`, `flutter pub get`, and run
`flutter analyze lib/` until clean. The same pattern applies to
wallpaper (`wallpaper_service.dart` + profile keys in
`originals-full/lib/services/user_profile_service.dart` + setup
item in `originals-full/lib/widgets/first_run_setup_sheet.dart`),
voice notes (`voice_note_service.dart` + Log wiring in
`originals-full/lib/screens/log_screen.dart` + ducking in
`originals-full/lib/services/audio_coordinator.dart`), Report
extras (`originals-full/lib/screens/report_screen.dart`), and
sharing (`share_card.dart` + `share_preview_sheet.dart` +
`report_summary_card.dart` + Home button in
`originals-full/lib/screens/home_screen.dart`).
