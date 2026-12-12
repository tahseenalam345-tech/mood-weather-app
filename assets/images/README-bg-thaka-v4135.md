# Mood Weather — Thaka Hua background artwork (v4.13.5)

## What's inside

- `bg_thaka.png` (1152×2048, 9:16, ~1.9 MB) — photorealistic deep
  cosmic night sky over a tranquil dark mountain horizon: pitch
  obsidian-black space blending into deep midnight indigo and soft
  violet-blue nebula stardust, a realistic silver-white crescent
  moon glowing softly in the upper-left sky, a distant softly
  blurred ringed planet on the right horizon, thousands of crisp
  pinpoint stars, and serene dark mountain silhouettes at the very
  bottom reflecting faint starlight. No text, no watermarks, no
  center liquid orb inside the image.

## Placement (one time)

1. Pull the latest code first:
   `git checkout -- android/local.properties pubspec.lock`
   `git pull origin main`
   `flutter pub get`
2. Unzip this ZIP into your project's `assets/images/` folder,
   next to `bg_khush.png`, `bg_udaas.png`, `bg_ghussa.png` and
   `bg_pareshan.png` — so the file lands at
   `assets/images/bg_thaka.png`.
3. `flutter clean`
4. `flutter run`

## Notes

- The old Thaka scene (the `cosmos_night.frag` GPU shader, the
  `moon_crescent_3d.png` crescent overlay and the `planet_rings.png`
  planet overlay) is DELETED in v4.13.5 — the new artwork already
  contains the crescent moon and the ringed planet inside the
  image, so the overlays would double them. If you still have
  `assets/overlays/moon_crescent_3d.png` or
  `assets/overlays/planet_rings.png` locally, they are unused now.
- Without `bg_thaka.png` in place, the app still runs on the dark
  obsidian/indigo mesh-gradient fallback — the cosmic artwork
  appears only after placement.
- The twinkling starlight, the shooting star every 5–7 seconds and
  the soft moonlit halo are lightweight painter overlays in code
  (no extra files needed).
