Mood Weather — Ambient Soundscapes (v4.10)
=============================================
Place these 6 MP3s in assets/audio/ of the mood-weather-app repo
(next to the existing khush.mp3, udaas.mp3, ... music files), then:
  flutter pub get
  flutter clean
  flutter run

Files (all royalty-free, Mixkit Sound Effects Free License):
- khush_morning.mp3  — "Morning birds" (Mixkit #2472), 3:29, morning breeze + birds
- udaas_rain.mp3     — "Thunderstorm and rain loop" (Mixkit #2402), 0:52, rain + thunder
- ghussa_storm.mp3   — "Evil storm atmosphere" (Mixkit #2404) mixed with "Campfire crackles" (#1330), 1:39, storm wind + fire
- thaka_night.mp3    — "Summer night crickets loop" (Mixkit #1789), 0:42, crickets + night wind
- pareshan_wind.mp3  — "Deep cinematic wind hum" (Mixkit #1177), 0:54, low hollow wind gusts
- sukoon_breeze.mp3  — "Natural ambience with flowing water and birds" (Mixkit #61), 0:48, gentle serene breeze

Note: no separate leaves+chime loop was found on Mixkit, so Sukoon uses
the closest serene alternative (flowing water + birds).
The app plays the Mixkit CDN copies as a remote fallback until these
files are placed; if neither is available, ambient sound stays silent
and the app keeps working.
