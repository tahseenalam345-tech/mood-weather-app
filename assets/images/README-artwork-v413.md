# Mood Weather — v4.13 artwork (bg_khush.png + bg_udaas.png)

Photorealistic 9:16 backgrounds for the Khush and Udaas moods.
The old GPU shaders are DELETED — these PNGs are the whole scene now.

## Placement (one time)

1. Copy BOTH files into the app's `assets/images/` folder:
   - `bg_khush.png`  -> `assets/images/bg_khush.png`
   - `bg_udaas.png`  -> `assets/images/bg_udaas.png`
2. Then run:
   - `flutter clean`
   - `flutter run`

## If you skip this

The app still works — it falls back to the mesh gradient behind
the missing image. Nothing crashes, no black screen. But the new
sunrise / storm valley will only appear once these two files are
in `assets/images/`.

## Files

- `bg_khush.png` (1152x2048): golden sunrise over a misty meadow
  valley — slate-blue dawn sky, golden-rimmed clouds, sun on the
  left horizon with sunbeams, hazy mountains, golden valley mist,
  sunlit green-gold meadow hills. No text, no orb, no birds.
- `bg_udaas.png` (1152x2048): dark stormy rain valley — billowing
  silver-grey / charcoal storm clouds across the top 35%, misty
  mountains, dark evergreen pines, wet dark-emerald mossy ground
  with a glistening winding stream. No text, no orb, no birds.
