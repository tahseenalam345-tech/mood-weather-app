# extra/ — hidden features (basic version v1.17.0)

On 13 Dec 2026 the app was converted to a **basic 3-page version** for a
project presentation: **Home / Weather / Log & Report** (+ the same login
page). Nothing was deleted permanently — every removed feature's code is
preserved here, byte-complete, so the full app can be restored after the
presentation.

**Restore point (pre-basic state): v1.16.0+1, commit
`a25175ce2277a00e4a0f6c7bc51be3a55b687555`** on `main`. That commit alone
restores everything (`git checkout a25175ce -- lib pubspec.yaml` or revert
the v1.17.0 commits). This folder is the same safety net inside the repo,
so restore also works without git history.

This folder is **outside `lib/`**, is not compiled, and is not listed in
pubspec assets. It does not affect the basic app in any way.

## What's here

`extra/lib/...` mirrors the original `lib/` paths. To restore a feature,
copy its file(s) back to the same path under `lib/` and re-add the wiring
listed below.

### Screens (`extra/lib/screens/`)
| File | Was |
|---|---|
| `settings_screen.dart` | Settings page (already commented out in v1.16.0; moved as-is, original code is inside the comments) |
| `onboarding_screen.dart` | First-launch onboarding (name/city questions) |
| `report_screen.dart` | Full Report page: ranges, donut, trend chart, correlation insights, tags analytics, share card, CSV export. The basic app keeps only a simple donut (`lib/widgets/mood_donut_card.dart`, adapted from this file) on the merged Log & Report page |

### Services (`extra/lib/services/`)
| File | Was |
|---|---|
| `audio_coordinator.dart` | Coordinator for ambient bed + Music/Tilawat (ducking, pill state, lifecycle stop-all, voice-note ducking, pre-warm) |
| `audio_service.dart` | Music/Tilawat player (just_audio, asset-first + remote fallback) |
| `ambient_sound_service.dart` | Per-mood ambient soundscapes + thunder clap |
| `audio_library.dart` | Track registry (mood sounds, Calm Music, Tilawat) |
| `audio_prefix_cache_service.dart` | Silent prefix pre-warm cache for Tilawat/Calm Music |
| `voice_note_service.dart` | Voice-note recorder + player + file storage (record + just_audio) |
| `app_lock_service.dart` | App lock options/logic (already commented out in v1.16.0; moved as-is) |
| `home_widget_service.dart` | Android home-screen widget sync (already commented out in v1.16.0; moved as-is) |
| `wallpaper_service.dart` | Wallpaper sync (already commented out in v1.16.0; moved as-is) |
| `reminder_service.dart` | Daily mood reminder notifications (already commented out in v1.16.0; moved as-is) |
| `weekly_report.dart` | Weekly-report computation for the Home card |

### Widgets (`extra/lib/widgets/`)
| File | Was |
|---|---|
| `audio_pill.dart` | Audio pill bar under the app bar (Home/Weather) |
| `audio_studio_sheet.dart` | Audio Studio sheet (Mood Sounds / Tilawat / Calm Music) |
| `share_card.dart` | Shareable mood card + frame/panels |
| `share_preview_sheet.dart` | Share-card preview sheet (screenshot → share/save to gallery) |
| `report_summary_card.dart` | Shareable report summary card |
| `weekly_report_card.dart` | Home weekly-report card |
| `mood_log_card.dart` | Older log card (already unused before v1.17.0) |
| `app_lock_screen.dart` | App lock screen (already commented out in v1.16.0; moved as-is) |
| `app_tour_overlay.dart` | Quick Tour spotlight overlay (already commented out in v1.16.0; moved as-is) |
| `first_run_setup_sheet.dart` | First-run setup sheet (already commented out in v1.16.0; moved as-is) |

### `extra/originals-v1.16.0/`
Byte-complete copies of the shared files **before** the basic conversion:
`lib/main.dart`, `lib/screens/app_shell.dart`,
`lib/screens/home_screen.dart`, `lib/screens/log_screen.dart`,
`pubspec.yaml`. These contain every removed hook in its original place
(audio wiring, share, breathing, Mood Rescue, eye button, onboarding
gate, voice-note UI in the log, the 4-tab shell, …).

## Full restore (back to v1.16.0 exactly)

1. Copy every file from `extra/lib/` back to the same path under `lib/`
   (e.g. `extra/lib/screens/report_screen.dart` →
   `lib/screens/report_screen.dart`).
2. Copy the five files from `extra/originals-v1.16.0/` over their live
   counterparts (`lib/main.dart`, `lib/screens/app_shell.dart`,
   `lib/screens/home_screen.dart`, `lib/screens/log_screen.dart`,
   `pubspec.yaml`). This re-adds all wiring in one step — see the hook
   list below for what those files contain.
3. Delete `lib/widgets/mood_donut_card.dart` (basic-only donut; the full
   Report page has its own) — or leave it, it is harmless if unreferenced
   except for an unused-file lint.
4. Run `flutter pub get` (the restored pubspec brings back the removed
   dependencies, below), then `flutter analyze lib`.
5. Bump the version in pubspec if desired (v1.16.0+1 is what the restored
   pubspec says).

Assets were **not touched**: `assets/audio/`, `assets/images/`,
`assets/overlays/`, `assets/icons/` and the AndroidManifest (widget
receiver, RECORD_AUDIO / POST_NOTIFICATIONS / SET_WALLPAPER permissions)
are exactly as in v1.16.0, so restored features find everything in place.
Stored user data was not touched either: Hive profile fields (name, audio
choice, ambient mute/volume, lock options, onboarding flags) and mood-log
voice-note fields (`voiceNotePath`, `voiceNoteDurationSec`) are still
parsed and preserved by the basic app — editing an entry in the basic app
keeps its old voice fields, so voice notes reappear on restore.

## Removed wiring hooks (what the originals re-add)

### `lib/main.dart`
- Onboarding gate: `_showOnboarding`, per-account onboarding migration +
  seeding in `initState`, onboarding check in the `signedIn` handler, the
  `OnboardingScreen` branch in `build`, and `onResetOnboarding` passed to
  `AppShell`.
- All `DISABLED 2026-12-13` commented blocks from v1.16.0 (app lock gate +
  lifecycle observer, reminder init, tour seeding) — stripped from the
  basic `main.dart`, preserved verbatim in the original copy.

### `lib/screens/app_shell.dart` (2113 → ~1077 lines in basic)
- Audio: `AudioService` / `AmbientSoundService` / `AudioCoordinator`
  fields, init (choice, mute, volume default), `setMood` on mood select,
  `setTabMood` per tab (`_applyAmbientForTab`), coordinator `start()` +
  4 s pre-warm timer, lifecycle stop-all/resume
  (`WidgetsBindingObserver`), `_onAudioError` snackbar, dispose calls.
- Audio UI: `AudioPillBar` as AppBar `bottom` on Home/Weather (+54 px
  app-bar height), `_AmbientMuteButton` in app-bar actions,
  `_openAudioStudio`, `_toggleAmbientMuted`.
- Share: `_shareMoodCard` + `onShare` passed to Home.
- Breathing + Mood Rescue: `_breathing`, `_breathingTimer`,
  `_rescueDismissed`, `_startBreathing/_exitBreathing/_toggleBreathing`,
  `_startRescueBreathing`, `_playRescueTilawat`, `_dismissRescue`,
  `_showRescueCard`, and all matching `HomeScreen` arguments.
- Voice ducking: `onVoicePlaybackChanged` on `LogScreen` →
  coordinator `duckForVoiceNote()/unduckAfterVoiceNote()`.
- Thunder: `onLightningStrike: _ambientService.playThunder` on
  `LiveAtmosphereBackground`.
- Tabs: 4th tab `ReportScreen` child + Report nav item; nav label
  "Log" (basic: "Log & Report", 3 tabs).
- Greeting: `profileService.greeting()` (with name) — basic uses
  `UserProfileService.greetingFor(now, '')` (no name).
- Constructor params `audioService`, `ambientSoundService`,
  `onResetOnboarding`.
- All v1.16.0 `DISABLED` commented blocks (tour, setup sheet, widget /
  wallpaper / reminder sync, Settings tab + handlers) — stripped in
  basic, preserved verbatim in the original copy.
- Hint pill text: "Press & hold the eye icon…" (basic: "Press & hold to
  view full atmosphere").

### `lib/screens/home_screen.dart`
- Eye button (`Positioned` top-right, `Icons.visibility_outlined`,
  long-press admire) — basic replaces it with press-and-hold anywhere on
  Home (`GestureDetector` around the page, same `onAdmireStart/End`
  callbacks; orb/quote/mood taps and scrolling still win the gesture
  arena). Orb, artwork, animations and backgrounds were not touched.
- Breathe pill (`_BreathePill`), orb long-press → breathing,
  `breathingMode` passed to `LiquidOrbHero` (the hero's breathing code
  itself stayed in `lib/widgets/liquid_orb_hero.dart`, inactive).
- Mood Rescue card (`_MoodRescueCard`, `_RescueAction`) with Tilawat
  play/pause state from the coordinator.
- Weekly report section (`_weeklyReportSection`) and Share button
  (`_ShareButton`).
- Constructor params: `onShare`, `breathingMode`, `onToggleBreathing`,
  `onLongPressOrb`, `showRescueCard`, `rescueTilawatTitle`,
  `rescueTilawatId`, `audioStateListenable`, `onRescueBreathe`,
  `onRescueTilawat`, `onDismissRescue`, `heroKey`.

### `lib/screens/log_screen.dart`
- Voice notes: `_VoiceNotePlayer` field + init/dispose, entry-sheet
  recorder row (`_VoiceNoteRecorderRow`, `_VoiceNoteRecorderController`,
  `_Soundwave`, `_VoiceNoteRow` classes at the end of the file), voice
  fields in save (`voiceNotePath/clearVoiceNote/voiceNoteDurationSec`),
  voice row on entry cards, delete-stops-playback + voice-file deletion
  after Undo window, `onVoicePlaybackChanged` callback, notes-only
  filter counting voice entries, info-sheet voice text.
- Title "Your Mood Log" (basic: "Log & Report" + `MoodDonutCard` under
  the header card).

## Removed pubspec dependencies (re-add on restore)

Removed in v1.17.0 (versions as in v1.16.0):

```yaml
  share_plus: ^10.0.0
  screenshot: ^3.0.0
  gal: ^2.3.0
  just_audio: ^0.9.46
  package_info_plus: ^8.0.0
  flutter_local_notifications: ^19.0.0
  timezone: ^0.10.0
  flutter_timezone: ^4.0.0
  record: ^7.2.0
  local_auth: ^3.0.3
  path_provider: ^2.1.6
```

Kept on purpose: `home_widget: ^0.9.0` — the Android
`MoodWeatherWidgetProvider` Kotlin class extends its
`HomeWidgetProvider`, so removing it would break the Android build even
though the Dart sync code is hidden. Dev dependencies were left as-is.
