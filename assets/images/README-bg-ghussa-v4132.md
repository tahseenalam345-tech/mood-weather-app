# Mood Weather — Ghussa artwork v4.13.2

## What's inside
- `bg_ghussa.png` — NEW photorealistic erupting volcano (1152x2048, 9:16):
  towering dark volcanic peak in the center-background, bright molten
  orange-gold lava bursting from the crater, glowing lava rivers flowing
  down the rocky slopes, thick billowing ash smoke and steam, under
  turbulent dark charcoal/crimson storm clouds. No text, no orb inside.
  This REPLACES the v4.13.1 bg_ghussa.png (volcanic storm valley).

## Placement (one time)
1. Copy `bg_ghussa.png` into your project's `assets/images/` folder,
   OVERWRITING the old v4.13.1 file of the same name.
2. In the project folder run:
   `flutter clean`
   `flutter run`

## Notes
- The code (v4.13.2+1) is already on GitHub main — pull first, then
  place this PNG. Without the new PNG the app shows the dark crimson
  mesh-gradient fallback; the volcano artwork appears only after
  placement.
- The round bubble embers are gone: the overlay is now flickering
  teardrop flame tongues + sharp streak sparks (BlendMode.plus), a
  55-second flowing-lava shimmer, and 2-3 rising smoke/steam wisps.
- The Feeling pill now reads "Feeling: Ghussa — Intense & Fiery".
