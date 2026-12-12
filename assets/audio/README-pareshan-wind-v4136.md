# Pareshan wind — v4.13.6 replacement (READ THIS)

## Why a new file

The old `pareshan_wind.mp3` (Mixkit "Deep cinematic wind hum" #1177)
is a deep sub-300 Hz drone. Measured: full-band mean volume -13.6 dB,
but only -41.2 dB above 300 Hz and -61.8 dB above 1 kHz. A phone
speaker reproduces almost nothing below ~300 Hz, so the file PLAYS
but sounds like silence. That is why Pareshan had no audible sound
even though the code, the wiring, and the file were all fine.

This file is Mixkit "Wind blowing ambience" #2658 (Mixkit Free
License, no attribution), trimmed to a seamless 54-second loop
(measured loop point: last second -23.6 dB vs first second -23.1 dB).
Measured: full-band -21.5 dB, -26.5 dB above 300 Hz — clearly audible
on a phone speaker at the app's ambient volume.

The app code (v4.13.6) now points the Pareshan remote fallback at the
same #2658 file, so the bundled file and the CDN fallback match.

## Placement (one time)

1. Unzip this ZIP.
2. Copy `pareshan_wind.mp3` into your project's `assets/audio/`
   folder, OVERWRITING the old `pareshan_wind.mp3`.
3. Run:
   flutter clean
   flutter run

NOTE: this REPLACES the old ambient-audio ZIP for Pareshan. The other
five ambient files (khush_morning, udaas_rain, ghussa_storm,
thaka_night, sukoon_breeze) are unchanged — if you never placed them,
place them from the earlier ambient-audio ZIP as before.
