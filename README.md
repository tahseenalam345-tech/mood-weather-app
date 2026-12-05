# Mood Weather App (Flutter)

Your mood becomes the weather on screen. Pick a mood — Khush, Udaas,
Ghussa, Thaka Hua, Pareshan or Pur-Sukoon — and the whole screen morphs
into that mood's weather: sunny, rainy, stormy, night, foggy or calm.

## Design (final)

**Liquid style** — flowing orange / pink / violet gradients, glossy
translucent liquid blobs and orbs, frosted-glass cards, white text.
Each mood has its own liquid theme (see `lib/theme/mood_theme.dart`):

| Mood | Weather | Theme |
| --- | --- | --- |
| Khush | Sunny | Warm orange / pink / violet |
| Udaas | Rainy | Cool blue / violet, rain + lightning |
| Ghussa | Storm | Deep red / charcoal storm |
| Thaka Hua | Night | Deep indigo, moon + shooting stars |
| Pareshan | Fog | Grey / lavender drifting fog |
| Pur-Sukoon | Calm | Mint / teal, floating leaves |

## Features (all live)

1. **Mood selector** — 6 glossy liquid orbs; the theme morphs smoothly
   (~900 ms) when the mood changes.
2. **Animated weather** — CustomPainter particles per mood: sun +
   rainbow, rain + lightning, storm clouds + embers, moon + shooting
   stars, drifting fog, floating leaves.
3. **Motivational quotes** — 4 short original quotes per mood; tap the
   quote for the next one.
4. **Live weather** — real weather for your city from Open-Meteo (free,
   no API key). Device location when granted, otherwise the default
   city **Kharian**. The chip shows a LIVE badge only for real API
   data; offline it says so honestly and never fakes numbers. City
   search covers any Pakistani city.
5. **Interactions** — tap the open sky for a mood ripple; tilt the
   phone to stir the weather particles.
6. **Share card** — renders a 360×560 liquid mood card to PNG and opens
   the share sheet. The live weather line appears only when the weather
   is genuinely live.
7. **Daily mood log** — one entry per day, saved locally with Hive.
8. **Weekly report** — each logged mood as a share of the week's logged
   days, e.g. "60% sunny, 30% rainy", with an honest empty state when
   nothing is logged yet.

## Phase plan (4-day sprint, deadline Tue 8 Dec 2026)

| Phase | What | Status |
| --- | --- | --- |
| 0 | Setup: project, deps, folder structure | ✅ Done |
| 1 | Core + mood system: model, 6 themes, home screen, orbs, quotes | ✅ Done |
| 2 | Animated weather backgrounds (CustomPainter + particles) | ✅ Done |
| 3 | Live weather (Open-Meteo + geolocator) + quote polish | ✅ Done |
| 4 | Interactions: tap ripple, tilt, share card | ✅ Done |
| 5 | Mood log (Hive) + weekly report | ✅ Done |
| 6 | Polish + APK readiness | ✅ Done |

## Run

```sh
flutter pub get
flutter analyze        # must be clean
flutter test           # must pass
flutter run            # phone / emulator
```

First time after cloning, restore the binary assets (launcher icons,
`gradle-wrapper.jar`) — they cannot be stored through the GitHub API,
so they are not in this repo:

```sh
flutter create --org dev.kodrift --project-name mood_weather_app .
```

This only creates the missing files; it never overwrites the project's
`AndroidManifest.xml` or `Info.plist` (location permissions stay).

## APK

Build the release APK on a PC with Flutter 3.50.2+ and the Android SDK
(platform `android-36`):

```sh
flutter build apk --release
```

The APK lands at `build/app/outputs/flutter-apk/app-release.apk`.
It is signed with the debug keys (fine to install on your own phone,
not for the Play Store — a release keystore is a separate step).

If the build complains `Failed to find target with hash string
'android-36'`, install that platform once via Android Studio's SDK
Manager (or `sdkmanager "platforms;android-36"`).

**Backup path:** a GitHub Actions workflow (`.github/workflows/`) builds
the same release APK in the cloud and uploads it as an artifact — see
that file. The workflow file itself has to be created on GitHub by hand
(the API token used here cannot create workflow files).

## Project layout

```text
lib/
  main.dart            # app root (opens the Hive log box)
  models/mood.dart     # Mood enum: labels, weather, icon
  data/quotes.dart     # 4 original quotes per mood
  data/pakistani_cities.dart  # ~55 Pakistani cities for naming a position
  theme/mood_theme.dart # 6 liquid themes + lerp
  services/
    weather_service.dart   # live Open-Meteo weather + city search
    mood_log_service.dart  # Hive daily mood log
    weekly_report.dart     # week shares + summary line
  widgets/
    liquid_background.dart # morphing gradient + blobs + weather canvas
    weather_canvas.dart    # particle weather + tap ripple + tilt
    hero_weather.dart      # hero orb + mood art ring
    mood_orb.dart          # glossy selector orb
    weather_chip.dart      # live chip / loading / unavailable states
    city_search_sheet.dart # city search bottom sheet
    mood_log_card.dart     # last-7-days log
    weekly_report_card.dart# weekly shares + summary
    share_card.dart        # shareable mood card (PNG)
    glass_card.dart        # frosted-glass card
    placeholder_card.dart  # honest empty / unavailable states
  screens/home_screen.dart # home screen
```

## Notes

- No fake data anywhere: the weather chip shows a loading spinner
  (never a made-up temperature) while the live fetch runs, a LIVE
  badge only for real API data, and an honest "unavailable — tap to
  retry" state offline.
- Location permission (`ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`
  in `AndroidManifest.xml`) is used only to pick the live-weather city;
  without it the app falls back to Kharian.
- Flutter 3.50 moved Material out of the SDK: this project imports
  `package:material_ui/material_ui.dart` (official package) and uses
  `.withValues(alpha:)` instead of the deprecated `withOpacity`.
