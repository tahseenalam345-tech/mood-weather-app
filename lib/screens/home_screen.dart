import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../data/quotes.dart';
import '../models/mood.dart';
import '../services/weather_service.dart';
import '../theme/mood_theme.dart';
import '../widgets/liquid_background.dart';
import '../widgets/mood_orb.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/weather_chip.dart';

/// Home screen — Phase 1.
///
/// Title, live-weather chip (stub placeholder for now), one quote line,
/// and the 6-orb mood selector. Selecting a mood morphs the whole
/// liquid background (~900 ms). Mood log, weekly report and share are
/// honest placeholders until Phases 4–5.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Mood _selected = Mood.khush;
  int _quoteIndex = 0;
  late final Future<WeatherSnapshot> _weatherFuture;

  @override
  void initState() {
    super.initState();
    _weatherFuture = const WeatherService().currentWeather();
  }

  void _selectMood(Mood mood) {
    if (mood == _selected) return;
    setState(() {
      _selected = mood;
      _quoteIndex = 0;
    });
  }

  void _nextQuote() {
    final quotes = moodQuotes[_selected]!;
    setState(() {
      _quoteIndex = (_quoteIndex + 1) % quotes.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = MoodTheme.byMood[_selected]!;
    final String quote = moodQuotes[_selected]![_quoteIndex];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidBackground(
        theme: theme,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Title.
                const Text(
                  'Mood Weather',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ).animate().fadeIn(duration: 500.ms),
                const SizedBox(height: 18),
                // Hero liquid orb — Phase 2 turns this into live
                // weather art (sun, moon, rain drop, …).
                _HeroOrb(mood: _selected, theme: theme),
                const SizedBox(height: 16),
                // Live-weather chip (Phase 1 placeholder).
                Center(
                  child: FutureBuilder<WeatherSnapshot>(
                    future: _weatherFuture,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const WeatherChip(
                          snapshot: WeatherSnapshot(
                            temperatureC: 28,
                            city: 'Lahore',
                            condition: 'Sunny',
                            isLive: false,
                          ),
                        );
                      }
                      return WeatherChip(snapshot: snapshot.data!);
                    },
                  ),
                ),
                const SizedBox(height: 14),
                // Quote — tap for the next one.
                GestureDetector(
                  onTap: _nextQuote,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    transitionBuilder: (child, animation) =>
                        FadeTransition(opacity: animation, child: child),
                    child: Text(
                      '"$quote"',
                      key: ValueKey<String>(quote),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tap the quote for another one',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'HOW ARE YOU FEELING TODAY?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2.0,
                  ),
                ),
                const SizedBox(height: 16),
                // Mood selector — 6 glossy orbs, 3 x 2.
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.86,
                  ),
                  itemCount: Mood.values.length,
                  itemBuilder: (context, index) {
                    final mood = Mood.values[index];
                    return MoodOrb(
                      mood: mood,
                      screenTheme: theme,
                      selected: mood == _selected,
                      onTap: () => _selectMood(mood),
                    );
                  },
                ).animate().fadeIn(delay: 200.ms).slideY(
                      begin: 0.05, end: 0, duration: 500.ms),
                const SizedBox(height: 20),
                // Mood log placeholder (Phase 5).
                const PlaceholderCard(
                  icon: Icons.calendar_month_outlined,
                  title: 'MOOD LOG — THIS WEEK',
                  message:
                      'No moods logged yet. Your daily mood log arrives in Phase 5.',
                ),
                const SizedBox(height: 16),
                // Weekly report placeholder (Phase 5).
                const PlaceholderCard(
                  icon: Icons.bar_chart_outlined,
                  title: 'WEEKLY REPORT',
                  message: 'Your weekly mood report arrives in Phase 5.',
                ),
                const SizedBox(height: 16),
                // Share button (Phase 4).
                _ShareButton(
                  theme: theme,
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Share card arrives in Phase 4.'),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Large glossy orb at the top of the screen, showing the current mood.
class _HeroOrb extends StatelessWidget {
  const _HeroOrb({required this.mood, required this.theme});

  final Mood mood;
  final MoodTheme theme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOut,
        width: 170,
        height: 170,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: const Alignment(-0.3, -0.35),
            radius: 0.95,
            colors: [
              Colors.white.withValues(alpha: 0.75),
              theme.orbGlow.withValues(alpha: 0.65),
              theme.orbBase.withValues(alpha: 0.25),
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
          boxShadow: [
            BoxShadow(
              color: theme.orbGlow.withValues(alpha: 0.45),
              blurRadius: 40,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Center(
          child: Icon(mood.icon, color: Colors.white, size: 64),
        ),
      ),
    );
  }
}

/// Glossy share pill. Tapping it shows a placeholder note until Phase 4.
class _ShareButton extends StatelessWidget {
  const _ShareButton({required this.theme, required this.onTap});

  final MoodTheme theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            colors: [theme.orbGlow, theme.orbBase],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(
              color: theme.orbGlow.withValues(alpha: 0.4),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.share_outlined, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Text(
              'Share Mood & Weather Card',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
