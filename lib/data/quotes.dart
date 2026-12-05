import '../models/mood.dart';

/// Short motivational quotes, four per mood.
/// Original lines written for the app — no copyrighted text.
const Map<Mood, List<String>> moodQuotes = {
  Mood.khush: [
    'Breathe. The skies shift, so do we.',
    'Let the sunshine lift your spirit today.',
    'Stay sunny, keep smiling.',
    'Today is bright — and so are you.',
  ],
  Mood.udaas: [
    'Rain falls softly. I sit with the quiet.',
    'Even grey skies make room for rainbows.',
    'This rain will pass. You will stay.',
    'Soft rain, softer heart — take it slow.',
  ],
  Mood.ghussa: [
    'The storm is within. Breathe through the fire, let it fade.',
    'Storms pass. Keep going.',
    'Feel the thunder, then let it go.',
    'Even storms run out of rain.',
  ],
  Mood.thakaHua: [
    'Rest now. Even the moon rests, and rises again.',
    'Close your eyes. The stars will keep watch.',
    'Tired is not broken — it is a pause.',
    'Night is here to hold you, not to hurry you.',
  ],
  Mood.pareshan: [
    'Fog hides the road, not the destination.',
    'One small step is enough in the fog.',
    'Unclear today, clearer tomorrow.',
    'Breathe out the worry, breathe in the calm.',
  ],
  Mood.purSukoon: [
    'Breathe calm, take it slow.',
    'Peace is a quiet kind of strength.',
    'Leaves drift, worries drift — let them go.',
    'Calm is not empty. It is full of rest.',
  ],
};
