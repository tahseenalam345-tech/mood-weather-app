import 'package:material_ui/material_ui.dart';

/// v1.13.0 lightweight rendering — scroll activity bus.
///
/// [ScrollActivityListener] sits near the root of the shell and
/// flips [scrollActiveNotifier] the instant any scrollable
/// (Home / Weather / Log / Report, sheets, horizontal strips)
/// starts moving, and back when it ends. [PauseOnScroll] wraps
/// every continuously-animating subtree (ambient overlays,
/// hero orb pulse, mood-orb floats, audio EQ bars) in a
/// [TickerMode] driven by that notifier, so during a scroll the
/// GPU only composites the scrolling content — exactly how the
/// fast Settings screen behaves (no live blur, no continuous
/// background animation competing with the gesture).
final ValueNotifier<bool> scrollActiveNotifier = ValueNotifier<bool>(false);

/// The one scroll physics for every scroll view in the app
/// (v1.13.0): bouncing + always scrollable, so short pages
/// still respond to a drag and nothing feels stuck.
const ScrollPhysics kLightScrollPhysics = BouncingScrollPhysics(
  parent: AlwaysScrollableScrollPhysics(),
);

/// Listens for scroll notifications bubbling up from any
/// descendant scrollable and publishes them on
/// [scrollActiveNotifier]. Never consumes the notification.
class ScrollActivityListener extends StatelessWidget {
  const ScrollActivityListener({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification notification) {
        if (notification is ScrollStartNotification ||
            notification is ScrollUpdateNotification) {
          if (!scrollActiveNotifier.value) {
            scrollActiveNotifier.value = true;
          }
        } else if (notification is ScrollEndNotification) {
          if (scrollActiveNotifier.value) {
            scrollActiveNotifier.value = false;
          }
        }
        return false;
      },
      child: child,
    );
  }
}

/// Pauses every ticker in [child] while the user is scrolling
/// (v1.13.0) and resumes it the moment scrolling ends. Wrap
/// animation subtrees only — never a scrollable itself, whose
/// ballistic fling runs on its own ticker.
class PauseOnScroll extends StatelessWidget {
  const PauseOnScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: scrollActiveNotifier,
      builder: (context, scrolling, child) =>
          TickerMode(enabled: !scrolling, child: child!),
      child: child,
    );
  }
}
