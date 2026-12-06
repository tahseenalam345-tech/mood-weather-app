# Mood Weather App (Flutter)

Your mood becomes the weather on screen. Pick a mood — Khush, Udaas,
Ghussa, Thaka Hua, Pareshan or Pur-Sukoon — and the whole screen morphs
into that mood's weather: sunny, rainy, stormy, night, foggy or calm.

## Design (final, v3.1)

## Design (final, v4.0)

**Live video atmosphere** — the whole screen is a real animated scene:
a full-screen looping 9:16 .mp4 per mood (royalty-free stock video,
muted, `BoxFit.cover`, 800 ms cross-fade on mood change) composited
with the mood's 3D hero orb PNG in the hero area, behind frosted-glass
cards (`BackdropFilter` blur 22, 1.5px gradient border). Nothing is
drawn flat: no CustomPainter suns, moons, clouds, wind or petals —
the sun, rain, fire, stars, fog and petals are real video + real
Lottie. The v3.1 mesh gradient stays underneath as the fallback when
a video file is missing (a fresh pull before the delivered MP4s are
placed), so the app never crashes and never shows a black screen.

**Adaptive contrast (v4):** the video scenes are not all light.
Light/warm scenes (Khush, Pur-Sukoon) keep dark charcoal ink
`#2D2638` on light frosted glass (white 0.28). Dark/moody scenes
(Udaas, Ghussa, Thaka Hua, Pareshan) switch to crisp white text
`#FFFFFF` / `#F5F3F7` on dark-tinted frosted glass (black 0.25 +
1.2px white specular border), with a brighter accent, so every
label, quote and progress bar stays 100% readable over live rain,
fire, stars and fog. The quote is Playfair Display italic; the rest
is Plus Jakarta Sans. The orbs float gently (flutter_animate).

**Dynamic mood theming (v3.1):** switching moods animates the
ENTIRE screen over 600 ms — the mesh gradient morphs to the mood's
own colours, the hero swaps to that mood's tinted 3D liquid
variation (`assets/images/hero_<mood>.png`), the video cross-fades,
and a real Lottie animation fades in behind the glass cards where
it complements the video (Thaka Hua moon, Pareshan fog, Pur-Sukoon
pollen). The glass cards, progress-bar gradients, today borders
and bottom nav all adopt the active mood's accent colour. Udaas
gets a periodic lightning flash (white/blue, 0 → 0.25 → 0) so the
frosted glass cards catch the glow. Tap the open sky for a mood
ripple; tilt the phone and the video pans gently (parallax). See
`lib/theme/mood_theme.dart` and
`lib/widgets/live_atmosphere_background.dart`:

| Mood | Weather | Theme |
| --- | --- | --- |
| Khush | Sunny | Warm peach `#FDE4D2 → #F7C5A8 → #E8B4B8`, golden sunlight video, light scene |
| Udaas | Rainy | Misty blue `#DCE6F2 → #B5C7E3 → #9EA8C9`, rain-on-glass video + lightning flash, dark scene |
| Ghussa | Storm | Coral `#FAD2CC → #F29B8E → #C97B84`, blazing flames video, dark scene |
| Thaka Hua | Night | Twilight indigo `#D5D0E5 → #A39BC2 → #7A7299`, starry-sky video + moon Lottie, dark scene |
| Pareshan | Fog | Soft violet `#E5D9F2 → #C3B1E1 → #9A86BD`, misty-mountain video + fog Lottie, dark scene |
| Pur-Sukoon | Calm | Pastel rose `#F8E1E7 → #E6BCCD → #C49BB0`, pink-roses video + pollen Lottie, light scene |

## Features (all live)

1. **Mood selector** — 6 real 3D glass orbs; the whole screen morphs
   over 600 ms when the mood changes (mesh colours, hero orb,
   ambient Lottie, card accents); the selected orb glows and scales.
2. **Live video atmosphere** — a real looping .mp4 per mood behind
   the frosted glass (sunlight, rain-on-glass, flames, starry sky,
   misty mountains, pink roses), 800 ms cross-fade on mood change,
   tilt parallax, Udaas lightning flash, and the v3.1 mesh gradient
   as the fallback when a video file is missing. Nothing is drawn
   flat.
3. **Motivational quotes** — 4 short original quotes per mood; tap the
   quote for the next one. The home quote is
   "Breathe. The skies shift, so do we."
4. **Live weather** — real weather for your city from Open-Meteo (free,
   no API key). Device location when granted, otherwise the default
   city **Kharian**. The chip shows a LIVE badge only for real API
   data; offline it says so honestly and never fakes numbers. City
   search covers any Pakistani city.
5. **Interactions** — tap the open sky for a mood ripple; tilt the
   phone to pan the live video (parallax).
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
| 3.1.0 | Dynamic mood theming: per-mood mesh morph (600 ms), per-mood 3D hero variations, Lottie ambient animations, accent-synced cards/nav | ✅ Done |
| 4.0.0 | Live video atmosphere: full-screen looping .mp4 per mood, 800 ms cross-fade, adaptive contrast (white text + dark glass on dark scenes), Udaas lightning flash, tilt parallax, tap ripples only (drawn-weather particles removed) | ✅ Done |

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
`orb_sukoon.png`), the 6 per-mood hero variations
(`hero_khush.png`, `hero_udaas.png`, `hero_ghussa.png`,
`hero_thaka.png`, `hero_pareshan.png`, `hero_sukoon.png`) in
`assets/images/`, the 7 MP3s in `assets/audio/`, the 6 video loops
(`mood_khush.mp4`, `mood_udaas.mp4`, `mood_ghussa.mp4`,
`mood_thaka.mp4`, `mood_pareshan.mp4`, `mood_sukoon.mp4`) in
`assets/videos/`, and the app icon in `assets/icon/` — ask the
maintainer for the asset ZIPs. The 6 Lottie animations live in
`assets/lottie/` and ARE in the repo (they are text JSON, so they
travel with the code). **The app still runs without the PNGs and
MP4s**: each orb falls back to a gradient orb, the hero falls back
to the original `hero_liquid_orb.png`, and the background falls back
to the v3.1 mesh gradient, so a fresh pull works before the files
are placed.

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
    liquid_background.dart # per-mood mesh morph (600 ms) + ambient layer
    ambient_layer.dart     # per-mood Lottie animation + soft glow
    weather_canvas.dart    # soft particles + tap ripple + tilt
    liquid_orb_hero.dart   # per-mood hero PNG orb + frosted weather pill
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
- The 7 orb PNGs, 6 hero variations, 7 MP3s and the app icon are
  binary assets delivered separately (GitHub API cannot store them);
  the app runs with gradient-orb fallbacks until they are placed in
  `assets/`. The 6 Lottie animations in `assets/lottie/` are text
  and live in the repo.
