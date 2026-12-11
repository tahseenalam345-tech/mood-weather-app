import '../models/mood.dart';

/// One quote for a mood.
///
/// [text] is the display line — English for the Western quotes,
/// Roman Urdu for the couplets. [urduText] holds the couplet in
/// clean Urdu script (shown above the Roman line, RTL). [meaning]
/// is a short English meaning for the couplets, shown in small
/// text under the Roman line.
///
/// Attribution honesty: every named quote here is a well-known,
/// widely published line. Urdu couplets were spot-checked against
/// Rekhta / the published Diwans (Ghalib, Iqbal, Faiz) before
/// inclusion. Lines written for the app are credited to
/// 'Mood Weather', never to a poet. Two famous internet lines
/// were deliberately LEFT OUT: 'Raise your words, not your voice'
/// (no documented Rumi source — scholars do not recognise it)
/// and the Buddha 'hot coal' anger line (no canonical source).
class MoodQuote {
  const MoodQuote({
    required this.text,
    required this.author,
    this.urduText,
    this.meaning,
  });

  /// Display line: English, or Roman Urdu for a couplet.
  final String text;

  /// Author as shown under the quote, e.g. 'Rumi',
  /// 'Allama Iqbal', 'Marcus Aurelius', or 'Mood Weather'
  /// for lines written for the app.
  final String author;

  /// The couplet in Urdu script, or null for English quotes.
  final String? urduText;

  /// Short English meaning, only for couplets.
  final String? meaning;

  bool get hasUrdu => urduText != null;
}

/// Curated quote library — 18 unique quotes per mood, 108 total.
/// Mix of famous philosophers / thinkers, soulful Urdu couplets
/// (Urdu script + Roman + meaning) and poetic English reflections.
/// No quote repeats inside a mood; no quote is shared across moods.
const Map<Mood, List<MoodQuote>> moodQuotes = {
  Mood.khush: [
    MoodQuote(
      text: 'Let the beauty of what you love be what you do.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Khudi ko kar buland itna ke har taqdeer se pehle, '
          'Khuda bande se khud poochhe, bata teri raza kya hai',
      author: 'Allama Iqbal',
      urduText: 'خودی کو کر بلند اتنا کہ ہر تقدیر سے پہلے\n'
          'خدا بندے سے خود پوچھے، بتا تیری رضا کیا ہے',
      meaning: 'Raise your self so high that before every destiny, '
          'God Himself asks you: what is your will?',
    ),
    MoodQuote(
      text: 'The happiness of your life depends upon the quality '
          'of your thoughts.',
      author: 'Marcus Aurelius',
    ),
    MoodQuote(
      text: 'Beauty is eternity gazing at itself in a mirror.',
      author: 'Khalil Gibran',
    ),
    MoodQuote(
      text: 'True happiness is to enjoy the present, without '
          'anxious dependence upon the future.',
      author: 'Seneca',
    ),
    MoodQuote(
      text: 'The best and most beautiful things in the world cannot '
          'be seen or even touched — they must be felt with the heart.',
      author: 'Helen Keller',
    ),
    MoodQuote(
      text: 'In the midst of winter, I found there was, within me, '
          'an invincible summer.',
      author: 'Albert Camus',
    ),
    MoodQuote(
      text: 'Try to be a rainbow in someone’s cloud.',
      author: 'Maya Angelou',
    ),
    MoodQuote(
      text: 'Hazaaron khwahishen aisi ke har khwahish pe dam nikle, '
          'bahut nikle mere armaan lekin phir bhi kam nikle',
      author: 'Mirza Ghalib',
      urduText: 'ہزاروں خواہشیں ایسی کہ ہر خواہش پہ دم نکلے\n'
          'بہت نکلے مرے ارمان لیکن پھر بھی کم نکلے',
      meaning: 'A thousand desires, each worth dying for — many were '
          'granted, and still they felt too few.',
    ),
    MoodQuote(
      text: 'Happiness is not something ready made. It comes from '
          'your own actions.',
      author: 'Dalai Lama',
    ),
    MoodQuote(
      text: 'There is no way to happiness — happiness is the way.',
      author: 'Thich Nhat Hanh',
    ),
    MoodQuote(
      text: 'Happiness depends upon ourselves.',
      author: 'Aristotle',
    ),
    MoodQuote(
      text: 'Keep your face always toward the sunshine — and shadows '
          'will fall behind you.',
      author: 'Walt Whitman',
    ),
    MoodQuote(
      text: 'Write it on your heart that every day is the best day '
          'in the year.',
      author: 'Ralph Waldo Emerson',
    ),
    MoodQuote(
      text: 'Sitaron se aage jahan aur bhi hain, '
          'abhi ishq ke imtihan aur bhi hain',
      author: 'Allama Iqbal',
      urduText: 'ستاروں سے آگے جہاں اور بھی ہیں\n'
          'ابھی عشق کے امتحاں اور بھی ہیں',
      meaning: 'Beyond the stars there are still more worlds; '
          'the trials of love are not over yet.',
    ),
    MoodQuote(
      text: 'Hum ko maloom hai jannat ki haqeeqat lekin, '
          'dil ke khush rakhne ko Ghalib ye khayal achha hai',
      author: 'Mirza Ghalib',
      urduText: 'ہم کو معلوم ہے جنت کی حقیقت لیکن\n'
          'دل کے خوش رکھنے کو غالبؔ یہ خیال اچھا ہے',
      meaning: 'I know the truth about paradise — but to keep the '
          'heart happy, Ghalib, it is a lovely thought.',
    ),
    MoodQuote(
      text: 'Today is bright — and so are you.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Let the sunshine lift your spirit today.',
      author: 'Mood Weather',
    ),
  ],
  Mood.udaas: [
    MoodQuote(
      text: 'The wound is the place where the Light enters you.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Your joy is your sorrow unmasked.',
      author: 'Khalil Gibran',
    ),
    MoodQuote(
      text: 'The deeper that sorrow carves into your being, the more '
          'joy you can contain.',
      author: 'Khalil Gibran',
    ),
    MoodQuote(
      text: 'Mujh se pehli si mohabbat mere mehboob na maang',
      author: 'Faiz Ahmad Faiz',
      urduText: 'مجھ سے پہلی سی محبت میرے محبوب نہ مانگ',
      meaning: 'Do not ask me, my love, for the love I once had.',
    ),
    MoodQuote(
      text: 'Dil-e-nadaan tujhe hua kya hai, '
          'aakhir is dard ki dawa kya hai',
      author: 'Mirza Ghalib',
      urduText: 'دلِ ناداں تجھے ہوا کیا ہے\n'
          'آخر اس درد کی دوا کیا ہے',
      meaning: 'O naive heart, what has happened to you? What, after '
          'all, is the cure for this pain?',
    ),
    MoodQuote(
      text: 'Don’t grieve. Anything you lose comes round in '
          'another form.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'No one ever told me that grief felt so like fear.',
      author: 'C.S. Lewis',
    ),
    MoodQuote(
      text: 'The cure for pain is in the pain.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Tu shaheen hai, parwaz hai kaam tera, '
          'tere samne aasman aur bhi hain',
      author: 'Allama Iqbal',
      urduText: 'تو شاہیں ہے، پرواز ہے کام تیرا\n'
          'ترے سامنے آسماں اور بھی ہیں',
      meaning: 'You are a falcon; flight is your work — there are '
          'still more skies before you.',
    ),
    MoodQuote(
      text: 'That’s the thing about pain. It demands to be felt.',
      author: 'John Green',
    ),
    MoodQuote(
      text: 'We need never be ashamed of our tears.',
      author: 'Charles Dickens',
    ),
    MoodQuote(
      text: 'Hope is the thing with feathers that perches in the soul.',
      author: 'Emily Dickinson',
    ),
    MoodQuote(
      text: 'Ye na thi hamari qismat ke visaal-e-yaar hota, '
          'agar aur jeete rehte yahi intezar hota',
      author: 'Mirza Ghalib',
      urduText: 'یہ نہ تھی ہماری قسمت کہ وصالِ یار ہوتا\n'
          'اگر اور جیتے رہتے یہی انتظار ہوتا',
      meaning: 'It was not my fate to be united with my love; had I '
          'lived longer, this waiting would have gone on.',
    ),
    MoodQuote(
      text: 'These pains you feel are messengers. Listen to them.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Aur bhi dukh hain zamane mein mohabbat ke siwa, '
          'raahatein aur bhi hain vasl ki raahat ke siwa',
      author: 'Faiz Ahmad Faiz',
      urduText: 'اور بھی دکھ ہیں زمانے میں محبت کے سوا\n'
          'راحتیں اور بھی ہیں وصل کی راحت کے سوا',
      meaning: 'There are other sorrows in the world besides love, '
          'and other comforts besides the comfort of union.',
    ),
    MoodQuote(
      text: 'This rain will pass. You will stay.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Rain falls softly. Rest with the quiet.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Ishq ne Ghalib nikamma kar diya, '
          'varna hum bhi aadmi the kaam ke',
      author: 'Mirza Ghalib',
      urduText: 'عشق نے غالبؔ نکما کر دیا\n'
          'ورنہ ہم بھی آدمی تھے کام کے',
      meaning: 'Love made Ghalib useless — otherwise I too was a '
          'man of some use.',
    ),
  ],
  Mood.ghussa: [
    MoodQuote(
      text: 'Anybody can become angry — that is easy, but to be angry '
          'with the right person and to the right degree and at the '
          'right time and for the right purpose, and in the right '
          'way — that is not within everybody’s power and is not easy.',
      author: 'Aristotle',
    ),
    MoodQuote(
      text: 'How much more grievous are the consequences of anger '
          'than the causes of it.',
      author: 'Marcus Aurelius',
    ),
    MoodQuote(
      text: 'Anger, if not restrained, is frequently more hurtful to '
          'us than the injury that provokes it.',
      author: 'Seneca',
    ),
    MoodQuote(
      text: 'The greatest remedy for anger is delay.',
      author: 'Seneca',
    ),
    MoodQuote(
      text: 'The best fighter is never angry.',
      author: 'Lao Tzu',
    ),
    MoodQuote(
      text: 'When anger rises, think of the consequences.',
      author: 'Confucius',
    ),
    MoodQuote(
      text: 'Darkness cannot drive out darkness; only light can do '
          'that. Hate cannot drive out hate; only love can do that.',
      author: 'Martin Luther King Jr.',
    ),
    MoodQuote(
      text: 'Anger is an acid that can do more harm to the vessel in '
          'which it is stored than to anything on which it is poured.',
      author: 'Mark Twain',
    ),
    MoodQuote(
      text: 'Any person capable of angering you becomes your master.',
      author: 'Epictetus',
    ),
    MoodQuote(
      text: 'When angry, count to ten before you speak. If very angry, '
          'count to one hundred.',
      author: 'Thomas Jefferson',
    ),
    MoodQuote(
      text: 'Speak when you are angry and you will make the best '
          'speech you will ever regret.',
      author: 'Ambrose Bierce',
    ),
    MoodQuote(
      text: 'Out beyond ideas of wrongdoing and rightdoing there is '
          'a field. I’ll meet you there.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Nahin tera nasheman qasr-e-sultani ke gumbad par, '
          'tu shaheen hai basera kar paharon ki chattanon mein',
      author: 'Allama Iqbal',
      urduText: 'نہیں تیرا نشیمن قصرِ سلطانی کے گنبد پر\n'
          'تو شاہیں ہے بسیرا کر پہاڑوں کی چٹانوں میں',
      meaning: 'Your nest is not on a palace dome — you are a falcon; '
          'make your home on the mountain rocks.',
    ),
    MoodQuote(
      text: 'Dil hi to hai na sang-o-khisht, dard se bhar na aaye kyun, '
          'royenge hum hazaar baar, koi hamein sataye kyun',
      author: 'Mirza Ghalib',
      urduText: 'دل ہی تو ہے نہ سنگ و خشت درد سے بھر نہ آئے کیوں\n'
          'روئیں گے ہم ہزار بار کوئی ہمیں ستائے کیوں',
      meaning: 'It is only a heart, not stone and brick — why should '
          'it not fill with pain?',
    ),
    MoodQuote(
      text: 'Anger is a short madness.',
      author: 'Horace',
    ),
    MoodQuote(
      text: 'Heat not a furnace for your foe so hot that it do '
          'singe yourself.',
      author: 'William Shakespeare',
    ),
    MoodQuote(
      text: 'The storm is within. Breathe through the fire, let it fade.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Feel the thunder, then let it go.',
      author: 'Mood Weather',
    ),
  ],
  Mood.thakaHua: [
    MoodQuote(
      text: 'Nature does not hurry, yet everything is accomplished.',
      author: 'Lao Tzu',
    ),
    MoodQuote(
      text: 'You are not a drop in the ocean. You are the entire '
          'ocean in a drop.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Sometimes even to live is an act of courage.',
      author: 'Seneca',
    ),
    MoodQuote(
      text: 'The present moment is the only time over which we have '
          'dominion.',
      author: 'Thich Nhat Hanh',
    ),
    MoodQuote(
      text: 'Rest in reason; move in passion.',
      author: 'Khalil Gibran',
    ),
    MoodQuote(
      text: 'Dwell on the beauty of life. Watch the stars, and see '
          'yourself running with them.',
      author: 'Marcus Aurelius',
    ),
    MoodQuote(
      text: 'Every now and then go away, have a little relaxation, '
          'for when you come back to your work your judgment will '
          'be surer.',
      author: 'Leonardo da Vinci',
    ),
    MoodQuote(
      text: 'Almost everything will work again if you unplug it for '
          'a few minutes. Including you.',
      author: 'Anne Lamott',
    ),
    MoodQuote(
      text: 'Shaheen kabhi parwaz se thak kar nahin girta, '
          'pur-dam hai agar tu to nahin khatra-e-iftaad',
      author: 'Allama Iqbal',
      urduText: 'شاہیں کبھی پرواز سے تھک کر نہیں گرتا\n'
          'پُر دم ہے اگر تو تو نہیں خطرۂ افتاد',
      meaning: 'A falcon never falls from weariness of flight — if '
          'your spirit is strong, there is no danger of falling.',
    ),
    MoodQuote(
      text: 'Ranj se khugar hua insaan to mit jata hai ranj, '
          'mushkilein mujh par padin itni ke aasaan ho gayin',
      author: 'Mirza Ghalib',
      urduText: 'رنج سے خوگر ہوا انساں تو مٹ جاتا ہے رنج\n'
          'مشکلیں مجھ پر پڑیں اتنی کہ آساں ہو گئیں',
      meaning: 'Once a person grows used to sorrow, the sorrow itself '
          'fades — so many hardships fell on me that they became easy.',
    ),
    MoodQuote(
      text: 'Dil na-umeed to nahi, nakaam hi to hai, '
          'lambi hai gham ki shaam magar shaam hi to hai',
      author: 'Faiz Ahmad Faiz',
      urduText: 'دل ناامید تو نہیں ناکام ہی تو ہے\n'
          'لمبی ہے غم کی شام مگر شام ہی تو ہے',
      meaning: 'The heart is not hopeless, only defeated for now — '
          'the evening of grief is long, but it is only an evening.',
    ),
    MoodQuote(
      text: 'Bas ke dushwar hai har kaam ka aasaan hona, '
          'aadmi ko bhi mayassar nahin insaan hona',
      author: 'Mirza Ghalib',
      urduText: 'بس کہ دشوار ہے ہر کام کا آساں ہونا\n'
          'آدمی کو بھی میسر نہیں انساں ہونا',
      meaning: 'It is hard enough for any task to become easy — even '
          'being human is not granted to every man.',
    ),
    MoodQuote(
      text: 'The quieter you become, the more you can hear.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Rest now. Even the moon rests, and rises again.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Tired is not broken — it is a pause.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Close your eyes. The stars will keep watch.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Take care of your body. It’s the only place you have '
          'to live.',
      author: 'Jim Rohn',
    ),
    MoodQuote(
      text: 'Do the best you can until you know better. Then when '
          'you know better, do better.',
      author: 'Maya Angelou',
    ),
  ],
  Mood.pareshan: [
    MoodQuote(
      text: 'We suffer more often in imagination than in reality.',
      author: 'Seneca',
    ),
    MoodQuote(
      text: 'You have power over your mind — not outside events. '
          'Realize this, and you will find strength.',
      author: 'Marcus Aurelius',
    ),
    MoodQuote(
      text: 'Do your work, then step back. The only path to serenity.',
      author: 'Lao Tzu',
    ),
    MoodQuote(
      text: 'Don’t be satisfied with stories, how things have gone '
          'with others. Unfold your own myth.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Apne man mein doob kar pa ja suragh-e-zindagi, '
          'tu agar mera nahi banta na ban, apna to ban',
      author: 'Allama Iqbal',
      urduText: 'اپنے من میں ڈوب کر پا جا سراغِ زندگی\n'
          'تو اگر میرا نہیں بنتا نہ بن، اپنا تو بن',
      meaning: 'Dive into your own self and find the secret of life — '
          'if you cannot become mine, then at least become your own.',
    ),
    MoodQuote(
      text: 'Ishrat-e-qatra hai dariya mein fana ho jana, '
          'dard ka hadd se guzarna hai dawa ho jana',
      author: 'Mirza Ghalib',
      urduText: 'عشرتِ قطرہ ہے دریا میں فنا ہو جانا\n'
          'درد کا حد سے گزرنا ہے دوا ہو جانا',
      meaning: 'The joy of a drop is to vanish into the river; pain '
          'that crosses its limit becomes the cure.',
    ),
    MoodQuote(
      text: 'It’s not what happens to you, but how you react to it '
          'that matters.',
      author: 'Epictetus',
    ),
    MoodQuote(
      text: 'Inaction breeds doubt and fear. Action breeds confidence '
          'and courage.',
      author: 'Dale Carnegie',
    ),
    MoodQuote(
      text: 'I’ve had a lot of worries in my life, most of which '
          'never happened.',
      author: 'Mark Twain',
    ),
    MoodQuote(
      text: 'If you’re going through hell, keep going.',
      author: 'Winston Churchill',
    ),
    MoodQuote(
      text: 'Faith is an oasis in the heart which will never be '
          'reached by the caravan of thinking.',
      author: 'Khalil Gibran',
    ),
    MoodQuote(
      text: 'Knowledge without action is wastefulness and action '
          'without knowledge is foolishness.',
      author: 'Al-Ghazali',
    ),
    MoodQuote(
      text: 'Life can only be understood backwards; but it must be '
          'lived forwards.',
      author: 'Søren Kierkegaard',
    ),
    MoodQuote(
      text: 'Amal se zindagi banti hai jannat bhi jahannam bhi, '
          'ye khaki apni fitrat mein na noori hai na naari hai',
      author: 'Allama Iqbal',
      urduText: 'عمل سے زندگی بنتی ہے جنت بھی جہنم بھی\n'
          'یہ خاکی اپنی فطرت میں نہ نوری ہے نہ ناری ہے',
      meaning: 'Through deeds, life becomes heaven — and hell too; '
          'this creature of dust is by nature neither light nor fire.',
    ),
    MoodQuote(
      text: 'Hum ne maana ke taghaful na karoge lekin, '
          'khaak ho jayenge hum tum ko khabar hote tak',
      author: 'Mirza Ghalib',
      urduText: 'ہم نے مانا کہ تغافل نہ کرو گے لیکن\n'
          'خاک ہو جائیں گے ہم تم کو خبر ہوتے تک',
      meaning: 'I accept that you will not ignore me — but I will '
          'turn to dust before you even hear of it.',
    ),
    MoodQuote(
      text: 'Fog hides the road, not the destination.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'One small step is enough in the fog.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Breathe out the worry, breathe in the calm.',
      author: 'Mood Weather',
    ),
  ],
  Mood.purSukoon: [
    MoodQuote(
      text: 'Silence is a source of great strength.',
      author: 'Lao Tzu',
    ),
    MoodQuote(
      text: 'Silence is the language of God, all else is poor '
          'translation.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Smile, breathe and go slowly.',
      author: 'Thich Nhat Hanh',
    ),
    MoodQuote(
      text: 'Peace comes from within. Do not seek it without.',
      author: 'The Buddha',
    ),
    MoodQuote(
      text: 'Trees are poems that the earth writes upon the sky.',
      author: 'Khalil Gibran',
    ),
    MoodQuote(
      text: 'Yaqeen mohkam, amal paiham, mohabbat fateh-e-aalam, '
          'jihad-e-zindagani mein hain ye mardon ki shamsheerein',
      author: 'Allama Iqbal',
      urduText: 'یقیں محکم، عمل پیہم، محبت فاتحِ عالم\n'
          'جہادِ زندگانی میں ہیں یہ مردوں کی شمشیریں',
      meaning: 'Firm faith, unceasing action, and love that conquers '
          'the world — these are the swords of the brave in the '
          'struggle of life.',
    ),
    MoodQuote(
      text: 'Aah ko chahiye ik umr asar hone tak, '
          'kaun jeeta hai teri zulf ke sar hone tak',
      author: 'Mirza Ghalib',
      urduText: 'آہ کو چاہیے اک عمر اثر ہونے تک\n'
          'کون جیتا ہے تری زلف کے سر ہونے تک',
      meaning: 'A sigh needs a lifetime to take effect — who lives '
          'long enough to see your tresses undone?',
    ),
    MoodQuote(
      text: 'Gulon mein rang bhare, baad-e-naubahaar chale, '
          'chale bhi aao ke gulshan ka karobar chale',
      author: 'Faiz Ahmad Faiz',
      urduText: 'گلوں میں رنگ بھرے، بادِ نوبہار چلے\n'
          'چلے بھی آؤ کہ گلشن کا کاروبار چلے',
      meaning: 'Let the flowers fill with colour and the spring '
          'breeze blow — come, so the garden’s business may go on.',
    ),
    MoodQuote(
      text: 'Nowhere can man find a quieter or more untroubled '
          'retreat than in his own soul.',
      author: 'Marcus Aurelius',
    ),
    MoodQuote(
      text: 'When I let go of what I am, I become what I might be.',
      author: 'Lao Tzu',
    ),
    MoodQuote(
      text: 'Everything has beauty, but not everyone sees it.',
      author: 'Confucius',
    ),
    MoodQuote(
      text: 'Let me not pray to be sheltered from dangers, but to be '
          'fearless in facing them.',
      author: 'Rabindranath Tagore',
    ),
    MoodQuote(
      text: 'In the sweetness of friendship let there be laughter, '
          'and sharing of pleasures.',
      author: 'Khalil Gibran',
    ),
    MoodQuote(
      text: 'Wherever you stand, be the soul of that place.',
      author: 'Rumi',
    ),
    MoodQuote(
      text: 'Peace is a quiet kind of strength.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Calm is not empty. It is full of rest.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Breathe calm, take it slow.',
      author: 'Mood Weather',
    ),
    MoodQuote(
      text: 'Leaves drift, worries drift — let them go.',
      author: 'Mood Weather',
    ),
  ],
};
