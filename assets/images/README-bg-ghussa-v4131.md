# Mood Weather — Ghussa artwork (v4.13.1)

## What's inside

- `bg_ghussa.png` (1152×2048, 9:16, 2.4 MB) — photorealistic volcanic
  storm valley at night: dark crimson/charcoal storm clouds lit from
  below by fiery magma light, rugged obsidian cliffs with wind-blown
  smoke and mist, glowing molten lava cracks at the bottom. No text,
  no watermarks, no center orb inside the image.

## Placement (one time)

1. Pull the latest code first (see pull steps below).
2. Copy `bg_ghussa.png` into `assets/images/` in the project
   (next to `bg_khush.png` and `bg_udaas.png`).
3. Run `flutter clean` and then `flutter run`.

Without this file the app still runs — Ghussa falls back to the dark
crimson mesh gradient. The new volcanic artwork appears only after
the PNG is placed.

## Pull steps

```
git checkout -- android/local.properties pubspec.lock
git pull origin main
flutter pub get
flutter clean
flutter run
```

## What changed in v4.13.1

- `shaders/ghussa_storm.frag` and `lib/widgets/ghussa_storm.dart`
  are DELETED — the old flat brown/red shader is completely gone.
- Ghussa now renders `Image.asset('assets/images/bg_ghussa.png')`
  full-screen (BoxFit.cover) with an intense breathing zoom +
  wind sway (scale 1.03 → 1.09, moveX -8 → +8, 8 s, infinite
  reverse).
- Live overlay behind the center red orb and UI cards: rising
  orange-gold fire embers + fast diagonal wind gusts (lightweight
  particle painter — no Lottie file needed).
- Feeling card: dark-crimson frosted glass (black 0.45 + 1px
  glowing orange-red border). Labels stay crisp white (#FFFFFF).
  Bottom nav stays solid black 0.60.
