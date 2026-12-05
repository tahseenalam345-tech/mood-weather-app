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

## Features

1. **Mood selector** — 6 glossy liquid orbs; the theme morphs smoothly
   (~900 ms) when the mood changes.
2. **Motivational quotes** — 4 short quotes per mood; tap the quote for
   the next one.
3. **Live weather** — real weather for your city (Open-Meteo, free, no
   API key; Phase 3). Default/fallback city: **Kharian**.
4. **Interactive effects** — tap ripple, tilt (Phase 4).
5. **Daily mood log** — saved in a calendar (Hive, Phase 5).
6. **Weekly mood report** — e.g. "60% sunny, 30% rainy" (Phase 5).
7. **Share card** — mood card as PNG / WhatsApp text (Phase 4).

## Phase plan (4-day sprint, deadline Tue 8 Dec 2026)

| Phase | What | Status |
| --- | --- | --- |
| 0 | Setup: project, deps, folder structure | ✅ Done |
| 1 | Core + mood system: model, 6 themes, home screen, orbs, quotes | ✅ Done |
| 2 | Animated weather backgrounds (CustomPainter + particles) | Next |
| 3 | Quotes + live weather (Open-Meteo + geolocator) | — |
| 4 | Interactions: tap ripple, tilt, share card | — |
| 5 | Mood log (Hive) + weekly report | — |
| 6 | Polish + APK | — |

## Run

```sh
flutter pub get
flutter analyze        # must be clean
flutter run            # phone / emulator
flutter build web      # web preview
```

## APK

The Android APK is **not** built locally in this environment (the Gradle
daemon loopback is blocked). It is built via GitHub Actions (workflow
file to be created in the repo) or on the user's PC (Antigravity).

## Project layout

```text
lib/
  main.dart            # app root
  models/mood.dart     # Mood enum: labels, weather, icon
  data/quotes.dart     # 4 quotes per mood
  theme/mood_theme.dart # 6 liquid themes + lerp
  services/weather_service.dart # weather chip data (stub in Phase 1)
  widgets/
    liquid_background.dart  # morphing gradient + blobs
    mood_orb.dart           # glossy selector orb
    glass_card.dart         # frosted-glass card
    weather_chip.dart       # temperature + city pill
    placeholder_card.dart   # honest empty state for later phases
  screens/home_screen.dart  # home screen
```

## Notes

- Phase 1 shows a **placeholder** weather chip ("28° Lahore") wired to
  a `WeatherService` stub (`isLive: false`). No fake live data is shown.
- Mood log / weekly report / share sections are empty placeholders
  until Phases 4–5 — no invented data.
