import 'package:flutter_test/flutter_test.dart';

import 'package:mood_weather_app/models/mood.dart';
import 'package:mood_weather_app/services/audio_service.dart';
import 'package:mood_weather_app/services/user_profile_service.dart';

void main() {
  test('every mood has a track with an asset and a remote URL', () {
    for (final Mood mood in Mood.values) {
      final AudioTrack track = AudioService.musicTracks[mood]!;
      expect(track.assetPath, startsWith('assets/audio/'));
      expect(track.assetPath, endsWith('.mp3'));
      expect(track.remoteUrl, startsWith('https://'));
      expect(track.remoteUrl, endsWith('.mp3'));
    }
  });

  test('the tilawat track has an asset and a remote URL', () {
    const AudioTrack track = AudioService.tilawatTrack;
    expect(track.assetPath, 'assets/audio/tilawat.mp3');
    expect(track.remoteUrl, startsWith('https://'));
    expect(track.remoteUrl, endsWith('.mp3'));
  });

  // Widget test (not a plain test): constructing an AudioPlayer
  // touches just_audio's platform channel, which needs the Flutter
  // binding that only testWidgets initialises.
  testWidgets('trackFor follows the audio choice', (tester) async {
    final AudioService service = AudioService();
    // Music (default): the mood's own track.
    expect(
      service.trackFor(Mood.khush),
      AudioService.musicTracks[Mood.khush],
    );
    expect(
      service.trackFor(Mood.udaas),
      AudioService.musicTracks[Mood.udaas],
    );
    // Tilawat: the recitation, whatever the mood.
    await service.setChoice(AudioChoice.tilawat);
    expect(service.trackFor(Mood.khush), AudioService.tilawatTrack);
    expect(service.trackFor(Mood.ghussa), AudioService.tilawatTrack);
    // Back to music.
    await service.setChoice(AudioChoice.music);
    expect(
      service.trackFor(Mood.purSukoon),
      AudioService.musicTracks[Mood.purSukoon],
    );
  });
}
