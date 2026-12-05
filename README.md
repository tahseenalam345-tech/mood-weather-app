# Mood Weather App (Flutter)

Your mood becomes the weather on screen. Pick a mood — Khush, Udaas,
Ghussa, Thaka Hua, Pareshan or Pur-Sukoon — and the whole screen morphs
into that mood's weather: sunny, rainy, stormy, night, foggy or calm.

## Design (final, v3)

**Exact 3D liquid-glass** — the reference mockup, rebuilt 1:1. A warm
animated mesh gradient (peach `#F7C5A8`, cream `#FDE4D2`, dusty rose
`#D9A7C7`, muted lavender `#9E8FB2`) sits behind real 3D transparent
PNG orbs: a big liquid-splash hero orb and 6 glossy mood orbs with
minimalist white icons inside. Frosted-glass cards
(`BackdropFilter` blur 22, white 0.30 → 0.10 gradient, 1.5px gradient
border), capsule progress bars with inner white highlights, and a
glossy share pill. Text is dark charcoal ink `#2D2638` in
Plus Jakarta Sans; the quote is Playfair Display italic. The orbs
float gently (flutter_animate). Each mood keeps its own weather
particles (sun + rainbow, rain + lightning, storm + embers, moon +
shooting stars, fog, leaves) — see `lib/theme/mood_theme.dart`:

| Mood | Weather | Theme |
| --- | --- | --- |
| Khush | Sunny | Warm orange / pink / violet |
| Udaas | Rainy | Cool blue / violet, rain + lightning |
| Ghussa | Storm | Deep red / charcoal storm |
| Thaka Hua | Night | Deep indigo, moon + shooting stars |
| Pareshan | Fog | Grey / lavender drifting fog |
| Pur-Sukoon | Calm | Mint / teal, floating leaves |

## Features (all live)

1. **Mood selector** — 6 real 3D glass orbs; the theme morphs smoothly
   (~900 ms) when the mood changes; the selected orb glows and scales.
2. **Animated weather** — CustomPainter particles per mood: sun +
   rainbow, rain + lightning, storm clouds + embers, moon + shooting
   stars, drifting fog, floating leaves.
3. **Motivational quotes** — 4 short original quotes per mood; tap the
   quote for the next one. The home quote is
   "Breathe. The skies shift, so do we."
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
9. **Multi-page app** — top bar + bottom nav: Home / Log / Report /
   Settings. Personalized time-based greetings by name.
10. **Onboarding** — first launch asks the user's name, 3 personality
    questions, city (or auto-detect), and Music vs Tilawat.
11. **Music / Tilawat** — per-mood music plays from bundled MP3s
    (asset-first, remote-URL fallback); Tilawat plays Ayat al-Kursi
    recitation instead.
12. **Custom app icon** — liquid-orb icon (`assets/icon/app_icon.png`).

## Version history

| Version | What | Status |
| --- | --- | --- |
| 1.0.0 | Phases 0–6: setup, mood system, weather particles, live weather, interactions, log + report, polish | ✅ Done |
| 2.0.0 | Liquid-mockup redesign: multi-page shell, onboarding, greetings, settings, music/Tilawat, custom icon | ✅ Done |
| 3.0.0 | Exact liquid-glass UI: real 3D PNG orbs, mesh gradient, Google Fonts, ink text | ✅ Done |

## Run

```sh
flutter pub get
flutter analyze        # must be clean
flutter test           # must pass
flutter run            # phone / emulator
```

First time after cloning, restore the binary assets — they cannot be
stored through the GitHub API, so they are not in this repo:

```sh
flutter create --org dev.kodrift --project-name mood_weather_app .
```

This only creates the missing files; it never overwrites the project's
`AndroidManifest.xml` or `Info.plist` (location permissions stay).

Then place the 7 orb PNGs (`hero_liquid_orb.png`, `orb_khush.png`,
`orb_udaas.png`, `orb_ghussa.png`, `orb_thaka.png`, `orb_pareshan.png`,
`orb_sukoon.png`) in `assets/images/`, the 7 MP3s in `assets/audio/`,
and the app icon in `assets/icon/` — ask the maintainer for the asset
ZIP. **The app still runs without the PNGs**: each orb falls back to a
gradient orb, so a fresh pull works before the files are placed.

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
  theme/mood_theme.dart # 6 liquid themes + lerp + ink colours
  theme/app_fonts.dart  # Plus Jakarta Sans + Playfair Display helpers
  services/
    weather_service.dart   # live Open-Meteo weather + city search
    mood_log_service.dart  # Hive daily mood log
    weekly_report.dart     # week shares + summary line
    audio_service.dart     # per-mood music / Tilawat (just_audio)
    user_profile_service.dart # name, answers, city, audio choice
  widgets/
    liquid_background.dart # animated mesh gradient + weather canvas
    weather_canvas.dart    # particle weather + tap ripple + tilt
    liquid_orb_hero.dart   # hero PNG orb + frosted weather pill
    mood_orb.dart          # 3D PNG selector orb (+ gradient fallback)
    weather_chip.dart      # live chip / loading / unavailable states
    city_search_sheet.dart # city search bottom sheet
    mood_log_card.dart     # last-7-days log
    weekly_report_card.dart# weekly shares + summary
    share_card.dart        # shareable mood card (PNG)
    glass_card.dart        # frosted liquid-glass card (blur 22)
    placeholder_card.dart  # honest empty / unavailable states
    forecast_strip.dart    # 7-day forecast strip
  screens/
    home_screen.dart       # home screen (hero, orbs, log, report, share)
    app_shell.dart         # top bar + bottom nav shell
    onboarding_screen.dart # first-launch setup (7 steps)
    log_screen.dart        # full mood log
    report_screen.dart     # full weekly report
    settings_screen.dart   # name / city / audio / re-run onboarding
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
- The 7 orb PNGs, 7 MP3s and the app icon are binary assets delivered
  separately (GitHub API cannot store them); the app runs with
  gradient-orb fallbacks until they are placed in `assets/`.
