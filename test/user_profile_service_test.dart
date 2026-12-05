import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:mood_weather_app/services/user_profile_service.dart';

void main() {
  late Directory tempDir;
  late UserProfileService service;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('user_profile_test');
    Hive.init(tempDir.path);
    service = await UserProfileService.open();
  });

  tearDownAll(() async {
    await service.close();
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  setUp(() async {
    await service.setOnboardingDone(false);
    await service.setName('');
    await service.setAnswers(q1: '', q2: '', q3: '');
    await service.setCity(name: '', latitude: null, longitude: null);
    await service.setAudioChoice(AudioChoice.music);
  });

  test('starts with onboarding not done and no name', () {
    expect(service.onboardingDone, isFalse);
    expect(service.name, isEmpty);
    expect(service.cityName, isEmpty);
    expect(service.audioChoice, AudioChoice.music);
  });

  test('stores and reads back the name', () async {
    await service.setName('Tahseen');
    expect(service.name, 'Tahseen');
  });

  test('stores and reads back the three answers', () async {
    await service.setAnswers(
      q1: 'Mostly upbeat',
      q2: 'Music',
      q3: 'Evenings',
    );
    expect(service.q1, 'Mostly upbeat');
    expect(service.q2, 'Music');
    expect(service.q3, 'Evenings');
  });

  test('stores and reads back the city with coordinates', () async {
    await service.setCity(
      name: 'Lahore',
      latitude: 31.5204,
      longitude: 74.3587,
    );
    expect(service.cityName, 'Lahore');
    expect(service.cityLatitude, closeTo(31.5204, 0.0001));
    expect(service.cityLongitude, closeTo(74.3587, 0.0001));
  });

  test('clearing the city removes the coordinates', () async {
    await service.setCity(
      name: 'Lahore',
      latitude: 31.5204,
      longitude: 74.3587,
    );
    await service.setCity(name: '', latitude: null, longitude: null);
    expect(service.cityName, isEmpty);
    expect(service.cityLatitude, isNull);
    expect(service.cityLongitude, isNull);
  });

  test('stores the audio choice and onboarding flag', () async {
    await service.setAudioChoice(AudioChoice.tilawat);
    expect(service.audioChoice, AudioChoice.tilawat);
    await service.setOnboardingDone(true);
    expect(service.onboardingDone, isTrue);
  });

  test('greeting is time-based and uses the name', () {
    expect(
      UserProfileService.greetingFor(DateTime(2026, 12, 5, 8), 'Tahseen'),
      'Good morning, Tahseen',
    );
    expect(
      UserProfileService.greetingFor(DateTime(2026, 12, 5, 14), 'Tahseen'),
      'Good afternoon, Tahseen',
    );
    expect(
      UserProfileService.greetingFor(DateTime(2026, 12, 5, 19), 'Tahseen'),
      'Good evening, Tahseen',
    );
    expect(
      UserProfileService.greetingFor(DateTime(2026, 12, 5, 23), 'Tahseen'),
      'Good night, Tahseen',
    );
  });

  test('greeting without a name has no trailing comma', () {
    expect(
      UserProfileService.greetingFor(DateTime(2026, 12, 5, 8), ''),
      'Good morning',
    );
  });
}
