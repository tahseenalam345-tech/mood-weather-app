import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/mood_log_service.dart';
import '../services/user_profile_service.dart';
import '../services/voice_note_service.dart';
import '../services/weather_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/info_sheet.dart';
import '../widgets/mood_orb.dart';
import '../widgets/placeholder_card.dart';
import '../widgets/weather_condition_icon.dart';
import '../widgets/scroll_activity.dart';

/// Mood Log page (v1.1) — the full rich log.
///
/// Streak + totals header with live search, a monthly calendar
/// strip with coloured mood dots, mood / notes filter chips, and
/// a rich timeline (one frosted-glass card per entry, newest
/// first). Entries are created / edited in the entry bottom sheet
/// and deleted by swiping, with Undo. Nothing is faked: days with
/// no entry show no dot, and empty states say so plainly.
class LogScreen extends StatefulWidget {
  const LogScreen({
    super.key,
    required this.logService,
    required this.logUnavailable,
    required this.accent,
    this.theme,
    this.temperatureUnit = TemperatureUnit.celsius,
    this.snapshot,
    this.onLogChanged,
    this.onVoicePlaybackChanged,
  });

  final MoodLogService? logService;
  final bool logUnavailable;

  /// Active mood's accent colour — card borders, today ring.
  final Color accent;

  /// Active mood's theme — drives the adaptive text + glass.
  final MoodTheme? theme;

  /// Temperature unit for the weather badges (°C/°F at display
  /// time; stored values stay Celsius).
  final TemperatureUnit temperatureUnit;

  /// The shell's current live weather snapshot, attached to new
  /// entries from the sheet (only when live — never faked).
  final WeatherSnapshot? snapshot;

  /// Called after any add / edit / delete so the shell refreshes
  /// the Home week card and the Report page. [loggedMood] is the
  /// saved entry's mood (v1.11.0 — the home-screen widget syncs
  /// to it), or null for deletes / sample removal.
  final void Function(Mood? loggedMood)? onLogChanged;

  /// v1.10.3 — reports voice-note playback start/stop so the
  /// shell can duck the ambient bed under the note (and restore
  /// it after), exactly like Music/Tilawat.
  final ValueChanged<bool>? onVoicePlaybackChanged;

  @override
  State<LogScreen> createState() => LogScreenState();
}

/// Public state (v1.11.0) so the shell can open the entry sheet
/// from outside — the daily reminder notification tap lands
/// straight in a new entry.
class LogScreenState extends State<LogScreen> {
  // v1.12.1 contrast: filled accent surfaces use the deepened
  // filledAccent (white text ≥4.8:1); foreground accent marks on
  // a light scene use it too, dark scenes keep the bright accent.
  bool get _isDarkScene => widget.theme?.isDarkScene ?? false;
  Color get _filledAccent => widget.theme?.filledAccent ?? widget.accent;
  Color get _accentMark => _isDarkScene ? widget.accent : _filledAccent;
  Color get _headerColor => widget.theme?.headerTextColor ?? MoodTheme.ink;
  List<Shadow>? get _headerShadow => _isDarkScene
      ? null
      : <Shadow>[
          Shadow(color: Colors.black.withValues(alpha: 0.40), blurRadius: 10),
        ];

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const List<String> _weekdays = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  final TextEditingController _searchController = TextEditingController();

  /// Text currently in the search field (drives the clear button).
  String _searchText = '';

  /// Debounced query actually applied to the list (v1.15.0):
  /// typing no longer rebuilds/filter the whole page per keystroke.
  String _searchQuery = '';
  Timer? _searchDebounce;
  Mood? _moodFilter;
  bool _notesOnly = false;
  DateTime? _selectedDay;

  /// Expanded long notes, keyed by entry id so lazy-list recycling
  /// cannot lose or transfer the state (v1.15.0). Cleared when the
  /// filter changes.
  final Set<String> _expandedNoteIds = <String>{};

  /// Entries swiped away whose Hive delete is still finishing.
  /// Hiding them synchronously in onDismissed prevents the lazy
  /// list's "dismissed Dismissible still in tree" failure; a failed
  /// delete puts the card back.
  final Set<String> _pendingDeleteIds = <String>{};
  DateTime _displayMonth = DateTime(DateTime.now().year, DateTime.now().month);

  /// ONE voice-note player for the whole Log page (v1.6.0): a
  /// card's play button plays through this, so two notes never
  /// talk over each other. Its play/pause state comes only from
  /// the player's stream — never a local boolean.
  final VoiceNotePlayer _voicePlayer = VoiceNotePlayer();

  @override
  void initState() {
    super.initState();
    // v1.10.3 — duck the ambient bed while a voice note plays;
    // late playback errors say so plainly instead of the play
    // button silently doing nothing.
    _voicePlayer.playing.addListener(_onVoicePlayingChanged);
    _voicePlayer.onPlaybackError = () {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not play this voice note.')),
      );
    };
  }

  void _onVoicePlayingChanged() {
    widget.onVoicePlaybackChanged?.call(_voicePlayer.playing.value);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _voicePlayer.playing.removeListener(_onVoicePlayingChanged);
    _voicePlayer.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    final bool clearVisibilityChanged = _searchText.isEmpty != value.isEmpty;
    _searchText = value;
    if (clearVisibilityChanged && mounted) setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _searchQuery == value) return;
      setState(() {
        _searchQuery = value;
        _expandedNoteIds.clear();
      });
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _searchText = '';
      _searchQuery = '';
      _expandedNoteIds.clear();
    });
  }

  List<MoodLogEntry> get _allEntries =>
      widget.logService?.allRichEntries() ?? <MoodLogEntry>[];

  /// Filters the already-decoded cached entries. Search uses the
  /// service's cached lowercase note/tag text; the selected-day
  /// key is computed once, not per entry.
  List<MoodLogEntry> _filterEntries(List<MoodLogEntry> all) {
    final MoodLogService? service = widget.logService;
    final String q = _searchQuery.trim().toLowerCase();
    final String? selectedDayKey = _selectedDay == null
        ? null
        : MoodLogService.dateKey(_selectedDay!);
    return all.where((e) {
      if (_pendingDeleteIds.contains(e.id)) return false;
      if (_moodFilter != null && e.mood != _moodFilter) return false;
      if (_notesOnly && e.note.trim().isEmpty && !e.hasVoiceNote) {
        return false;
      }
      if (selectedDayKey != null &&
          MoodLogService.dateKey(e.timestamp) != selectedDayKey) {
        return false;
      }
      if (q.isNotEmpty && service != null && !service.matchesSearch(e, q)) {
        return false;
      }
      return true;
    }).toList();
  }

  void _notifyChanged([Mood? loggedMood]) =>
      widget.onLogChanged?.call(loggedMood);

  /// Opens a fresh entry sheet (v1.11.0 — reminder notification
  /// tap). No-op when storage is unavailable, so the tap never
  /// opens a sheet that cannot save.
  void openNewEntrySheet() {
    if (!mounted || widget.logService == null) return;
    _openEntrySheet();
  }

  Future<void> _deleteWithUndo(MoodLogEntry entry) async {
    if (_pendingDeleteIds.contains(entry.id)) return;
    // Synchronous removal first: in the lazy SliverList, awaiting
    // Hive before rebuilding leaves a dismissed Dismissible in the
    // tree. Persistence/Undo continue exactly as before.
    setState(() {
      _pendingDeleteIds.add(entry.id);
      _expandedNoteIds.remove(entry.id);
    });
    final MoodLogEntry? deleted = await widget.logService?.deleteEntry(
      entry.id,
    );
    if (deleted == null) {
      if (mounted) {
        setState(() => _pendingDeleteIds.remove(entry.id));
      }
      return;
    }
    // Stop its voice note if it was playing (v1.6.0).
    if (deleted.hasVoiceNote &&
        _voicePlayer.currentPath.value == deleted.voiceNotePath) {
      await _voicePlayer.stop();
    }
    if (!mounted) return;
    setState(() => _pendingDeleteIds.remove(entry.id));
    _notifyChanged();
    final String? voicePath = deleted.voiceNotePath;
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text('${deleted.mood.labelRoman} entry deleted.'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                await widget.logService?.upsertEntry(deleted);
                if (!mounted) return;
                setState(() {});
                _notifyChanged();
              },
            ),
          ),
        )
        .closed
        .then((SnackBarClosedReason reason) {
          // The delete is final only when the snackbar closes WITHOUT
          // Undo: only then is the voice-note file deleted, so an
          // undone delete never leaves an entry pointing at a gone
          // file.
          if (reason != SnackBarClosedReason.action && voicePath != null) {
            unawaited(VoiceNoteStorage.deleteFile(voicePath));
          }
        });
  }

  Future<void> _removeSamples() async {
    final int removed = await widget.logService?.removeSamples() ?? 0;
    if (!mounted) return;
    setState(() {});
    _notifyChanged();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          removed == 0
              ? 'No sample data to remove.'
              : 'Removed $removed sample ${removed == 1 ? 'entry' : 'entries'}.',
        ),
      ),
    );
  }

  void _openEntrySheet({MoodLogEntry? entry}) {
    final bool isEdit = entry != null;
    final WeatherSnapshot? live = widget.snapshot;
    final bool liveAvailable = live != null && live.isLive;
    // v1.10.2 — draft state MUST live outside the modal route's
    // builder. That builder is re-invoked on every MediaQuery
    // change (keyboard open/close changes viewInsets), so state
    // declared inside it silently reset to the original entry:
    // the user edited mood/tags/note, the keyboard reset the
    // draft, and Save faithfully wrote the un-edited values.
    // Hoisted here, every rebuilt sheet captures the same draft.
    Mood selectedMood = entry?.mood ?? Mood.khush;
    double intensity = (entry?.intensity ?? 5).toDouble().clamp(1, 10);
    final Set<String> tags = Set<String>.from(entry?.tags ?? <String>[]);
    final TextEditingController noteController = TextEditingController(
      text: entry?.note ?? '',
    );
    // v1.6.0 — the entry id is fixed up front so a voice note
    // recorded in this sheet already has its file name, and
    // the note survives a re-record (same id → same file).
    final String draftId =
        entry?.id ?? 'entry-${DateTime.now().microsecondsSinceEpoch}';
    String? voiceNotePath = entry?.voiceNotePath;
    int voiceNoteDurationSec = entry?.voiceNoteDurationSec ?? 0;
    // v1.10.2 — lets Save collect a still-running recording
    // instead of silently saving the entry without its voice
    // note (the recorder only reports the path on stop).
    // v1.10.4 — a plain controller instead of a GlobalKey: a
    // keyed subtree inside this modal route (which rebuilds on
    // every keyboard/MediaQuery change) can be grafted across
    // the route during teardown, which is exactly the shape of
    // the '_dependents.isEmpty' crash seen when recording
    // failed with the mic busy in a call.
    final _VoiceNoteRecorderController recorderController =
        _VoiceNoteRecorderController();
    // v1.10.4 — async recorder callbacks must never setState
    // into this sheet after it starts closing.
    bool sheetAlive = true;
    bool saving = false;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final Color ink = widget.theme?.textPrimary ?? MoodTheme.ink;
            final Color inkSoft =
                widget.theme?.textSecondary ?? MoodTheme.inkSoft;
            final bool darkSheet = widget.theme?.isDarkScene == true;
            final Size screenSize = MediaQuery.sizeOf(context);
            final double keyboardInset = MediaQuery.viewInsetsOf(context)
                .bottom;
            final double usableHeight = (screenSize.height - keyboardInset)
                .clamp(0.0, screenSize.height);
            // v1.14.0 — keep the normal ~55% design cap, but when
            // the keyboard is open also cap by the space actually
            // left above it. The internal scroll view then keeps
            // every field plus Save/Delete reachable instead of
            // the sheet extending behind the keyboard.
            final double sheetMaxHeight =
                usableHeight * 0.92 < screenSize.height * 0.55
                ? usableHeight * 0.92
                : screenSize.height * 0.55;
            return Padding(
              padding: EdgeInsets.only(bottom: keyboardInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: sheetMaxHeight),
                child: Container(
                  decoration: BoxDecoration(
                    color: widget.theme?.isDarkScene == true
                        ? const Color(0xFF1B1F32)
                        : Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      physics: kLightScrollPhysics,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: inkSoft.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          // v1.2.1 — header row with a close (X) button
                          // at the top-right; the 40px spacer on the
                          // left keeps the title visually centred.
                          Row(
                            children: [
                              const SizedBox(width: 40),
                              Expanded(
                                child: Text(
                                  isEdit ? 'Edit Entry' : 'Log Mood Entry',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: AppFonts.jakarta(
                                    color: ink,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.of(context).pop(),
                                tooltip: 'Close',
                                iconSize: 22,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(
                                  width: 40,
                                  height: 40,
                                ),
                                icon: Icon(Icons.close, color: ink),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _sheetWeatherRow(entry, liveAvailable),
                          const SizedBox(height: 20),
                          Text(
                            'HOW ARE YOU FEELING?',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jakarta(
                              color: inkSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 8,
                                  // Intrinsic row height for the 44px
                                  // orb + label; an aspect ratio made
                                  // the cell too short on narrow
                                  // phones at large font scales.
                                  mainAxisExtent: 80,
                                ),
                            itemCount: Mood.values.length,
                            itemBuilder: (context, i) {
                              final Mood mood = Mood.values[i];
                              final bool selected = mood == selectedMood;
                              final MoodTheme moodTheme =
                                  MoodTheme.byMood[mood]!;
                              return GestureDetector(
                                onTap: () =>
                                    setSheetState(() => selectedMood = mood),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? moodTheme.orbBase.withValues(
                                            alpha: 0.18,
                                          )
                                        : inkSoft.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: selected
                                          ? moodTheme.filledOrb
                                          : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      _MiniOrb(mood: mood, size: 44),
                                      const SizedBox(height: 6),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        child: Text(
                                          mood.labelRoman,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: AppFonts.jakarta(
                                            color: ink,
                                            fontSize: 12,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'INTENSITY',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.jakarta(
                                    color: inkSoft,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: MoodTheme
                                        .byMood[selectedMood]!
                                        .orbBase
                                        .withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    '${intensity.round()}/10 • '
                                    '${MoodLogEntry.intensityLabel(intensity.round())}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.jakarta(
                                      color: ink,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: intensity,
                            min: 1,
                            max: 10,
                            divisions: 9,
                            activeColor:
                                MoodTheme.byMood[selectedMood]!.filledOrb,
                            inactiveColor: inkSoft.withValues(alpha: 0.28),
                            thumbColor:
                                MoodTheme.byMood[selectedMood]!.filledOrb,
                            onChanged: (v) =>
                                setSheetState(() => intensity = v),
                          ),
                          Row(
                            children: [
                              for (final (int index, String label) in <String>[
                                'Mild 1–3',
                                'Moderate 4–7',
                                'Intense 8–10',
                              ].indexed)
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: index == 0
                                        ? Alignment.centerLeft
                                        : index == 1
                                        ? Alignment.center
                                        : Alignment.centerRight,
                                    child: Text(
                                      label,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: AppFonts.jakarta(
                                        color: inkSoft,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'CONTEXT / ACTIVITY',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jakarta(
                              color: inkSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in MoodLogEntry.fixedTags)
                                // v1.12.1 — custom chip, NOT FilterChip:
                                // FilterChip's translucent background
                                // painted over Material's light canvas
                                // (#FEF7FF), never reaching the dark
                                // sheet, so unselected chips were
                                // near-white pills with white labels.
                                // Opaque fills only: unselected sits
                                // on the sheet colour, selected is the
                                // deepened filledOrb + white label.
                                _TagChip(
                                  label: tag,
                                  selected: tags.contains(tag),
                                  darkSheet: darkSheet,
                                  ink: ink,
                                  selectedColor:
                                      MoodTheme.byMood[selectedMood]!.filledOrb,
                                  onTap: () => setSheetState(() {
                                    if (tags.contains(tag)) {
                                      tags.remove(tag);
                                    } else {
                                      tags.add(tag);
                                    }
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'JOURNAL NOTE',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jakarta(
                              color: inkSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: noteController,
                            cursorColor: ink,
                            maxLines: 4,
                            minLines: 3,
                            style: AppFonts.jakarta(color: ink, fontSize: 15),
                            decoration: InputDecoration(
                              hintText: "What's on your mind?",
                              hintStyle: AppFonts.jakarta(
                                color: inkSoft,
                                fontSize: 15,
                              ),
                              filled: true,
                              fillColor: inkSoft.withValues(alpha: 0.07),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'VOICE NOTE (UP TO 30S)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.jakarta(
                              color: inkSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _VoiceNoteRecorderRow(
                            controller: recorderController,
                            entryId: draftId,
                            initialPath: voiceNotePath,
                            initialSeconds: voiceNoteDurationSec,
                            accent: MoodTheme.byMood[selectedMood]!.filledOrb,
                            danger:
                                widget.theme?.dangerText ??
                                const Color(0xFFC62828),
                            ink: ink,
                            inkSoft: inkSoft,
                            onChanged: (String? path, int seconds) {
                              if (!sheetAlive) return;
                              setSheetState(() {
                                voiceNotePath = path;
                                voiceNoteDurationSec = seconds;
                              });
                            },
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: () async {
                                // v1.10.4 — one save at a time: a
                                // double-tap must not collect/pop
                                // twice while the first save runs.
                                if (saving) return;
                                saving = true;
                                final NavigatorState sheetNavigator =
                                    Navigator.of(sheetContext);
                                // v1.10.2 — if a take is still
                                // recording, stop and collect it
                                // first so the saved entry actually
                                // carries its voice note.
                                await recorderController.stopIfRecording();
                                final String note = noteController.text.trim();
                                final MoodLogEntry savedEntry;
                                if (isEdit) {
                                  savedEntry = entry.copyWith(
                                    mood: selectedMood,
                                    intensity: intensity.round(),
                                    tags: tags.toList(),
                                    note: note,
                                    voiceNotePath: voiceNotePath,
                                    clearVoiceNote: voiceNotePath == null,
                                    voiceNoteDurationSec: voiceNoteDurationSec,
                                  );
                                } else {
                                  final WeatherSnapshot? snap = liveAvailable
                                      ? live
                                      : null;
                                  savedEntry =
                                      MoodLogEntry.fromSnapshot(
                                        id: draftId,
                                        mood: selectedMood,
                                        timestamp: DateTime.now(),
                                        snapshot: snap,
                                      ).copyWith(
                                        intensity: intensity.round(),
                                        tags: tags.toList(),
                                        note: note,
                                        voiceNotePath: voiceNotePath,
                                        voiceNoteDurationSec:
                                            voiceNoteDurationSec,
                                      );
                                }
                                try {
                                  if (isEdit) {
                                    await widget.logService?.updateEntry(
                                      savedEntry,
                                    );
                                  } else {
                                    await widget.logService?.addEntry(
                                      savedEntry,
                                    );
                                  }
                                } catch (_) {
                                  // Never close on a failed save and
                                  // pretend it worked — keep the sheet
                                  // (and the draft) open and say so.
                                  if (sheetContext.mounted) {
                                    ScaffoldMessenger.of(sheetContext)
                                        .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Could not save the entry. '
                                              'Please try again.',
                                            ),
                                          ),
                                        );
                                  }
                                  saving = false;
                                  return;
                                }
                                if (!mounted) return;
                                setState(() {
                                  // v1.10.2 — a just-saved entry must
                                  // be visible: if an active mood /
                                  // notes / day / search filter would
                                  // hide it (e.g. its mood was edited
                                  // away from the filtered mood),
                                  // clear the filters instead of
                                  // letting it silently vanish.
                                  final bool visible = _filterEntries(
                                    _allEntries,
                                  ).any((e) => e.id == savedEntry.id);
                                  if (!visible) {
                                    _moodFilter = null;
                                    _notesOnly = false;
                                    _selectedDay = null;
                                    _searchDebounce?.cancel();
                                    _searchText = '';
                                    _searchQuery = '';
                                    _searchController.clear();
                                    _expandedNoteIds.clear();
                                  }
                                });
                                _notifyChanged(savedEntry.mood);
                                sheetNavigator.pop();
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    MoodTheme.byMood[selectedMood]!.filledOrb,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                isEdit ? 'Save Changes' : 'Save Entry',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppFonts.jakarta(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          if (isEdit) ...[
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () async {
                                Navigator.of(sheetContext).pop();
                                await _deleteWithUndo(entry);
                              },
                              icon: Icon(
                                Icons.delete_outline,
                                color:
                                    widget.theme?.dangerText ??
                                    const Color(0xFFC62828),
                              ),
                              label: Text(
                                'Delete entry',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.jakarta(
                                  color:
                                      widget.theme?.dangerText ??
                                      const Color(0xFFC62828),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      sheetAlive = false;
      // v1.18.1 fix (kept through the v1.19.0 restore) — do NOT
      // dispose synchronously here. The sheet route's future
      // completes the moment pop() is called, but the sheet (and
      // its note TextField) stays in the tree for the whole exit
      // animation, and closing the keyboard rebuilds it via
      // MediaQuery viewInsets during that exit. Disposing
      // immediately left the still-mounted TextField holding a
      // disposed controller — "A TextEditingController was used
      // after being disposed" on Save, cascading into the
      // framework's '_dependents.isEmpty' assertion
      // (framework.dart:6286) on device. Defer disposal until the
      // exit animation (and keyboard) have finished; each sheet
      // opening creates its own controller, so a quick reopen
      // never touches this one.
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        noteController.dispose();
      });
    });
  }

  Widget _sheetWeatherRow(MoodLogEntry? entry, bool liveAvailable) {
    final Color ink = widget.theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = widget.theme?.textSecondary ?? MoodTheme.inkSoft;
    final WeatherSnapshot? live = widget.snapshot;
    final WeatherSnapshot? liveSnap = liveAvailable ? live : null;
    // Edits keep the entry's own stored weather; new entries show
    // the live snapshot that will be attached (or an honest
    // "unavailable" when there is none).
    final WeatherCondition? cond =
        entry?.weatherCondition ?? liveSnap?.condition;
    final double? tempC = entry?.temperatureC ?? liveSnap?.temperatureC;
    final String? city = entry?.city ?? liveSnap?.city;
    final bool? isDay = entry?.isDay ?? liveSnap?.isDay;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: inkSoft.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          if (cond != null)
            WeatherConditionIcon(
              condition: cond,
              isDay: isDay ?? true,
              size: 30,
              color: ink,
            )
          else
            Icon(Icons.cloud_off_outlined, color: inkSoft, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              cond != null && tempC != null && city != null
                  ? '${widget.temperatureUnit.format(tempC)} $city • '
                        '${cond.label}'
                  : 'Weather unavailable — no snapshot will be attached.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(
                color: ink,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color ink = widget.theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = widget.theme?.textSecondary ?? MoodTheme.inkSoft;
    final Color inkFaint = widget.theme?.textFaint ?? MoodTheme.inkFaint;

    if (widget.logService == null || widget.logUnavailable) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          physics: kLightScrollPhysics,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Column(
            children: [
              _title(ink, inkSoft),
              const SizedBox(height: 18),
              PlaceholderCard(
                icon: Icons.calendar_month_outlined,
                title: 'MOOD LOG',
                message:
                    'The mood log could not be opened on this device, '
                    'so entries cannot be saved yet.',
                theme: widget.theme,
              ),
            ],
          ),
        ),
      );
    }

    // v1.15.0 performance: one cached decode per build (the
    // service caches entries + derived maps), then a lazy sliver
    // list. The old SingleChildScrollView + Column built, laid
    // out and painted EVERY card on every build, and each build
    // re-decoded/re-sorted all Hive JSON several times.
    final List<MoodLogEntry> all = _allEntries;
    final List<MoodLogEntry> entries = _filterEntries(all);
    final int streak = widget.logService!.currentStreak();
    final bool hasSamples = widget.logService!.hasSamples;
    final Map<String, List<Mood>> moodsByDay = widget.logService!.moodsByDay;
    final int displayedTotal = all.length - _pendingDeleteIds.length;
    final Map<String, int> entryIndexById = <String, int>{
      for (int i = 0; i < entries.length; i++) entries[i].id: i,
    };

    final Widget header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _title(ink, inkSoft),
        const SizedBox(height: 18),
        _headerCard(ink, inkSoft, inkFaint, streak, displayedTotal),
        if (hasSamples) ...[const SizedBox(height: 10), _sampleRow(inkSoft)],
        const SizedBox(height: 18),
        _monthSwitcher(ink, inkSoft),
        const SizedBox(height: 12),
        _calendarStrip(ink, inkSoft, moodsByDay),
        const SizedBox(height: 16),
        _filterChips(ink),
        const SizedBox(height: 18),
        if (all.isEmpty)
          GlassCard(
            frosted: false,
            accent: widget.accent,
            theme: widget.theme,
            child: Column(
              children: [
                Icon(Icons.eco_outlined, color: inkSoft, size: 36),
                const SizedBox(height: 12),
                Text(
                  'No moods logged yet…',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(
                    color: ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Use the + button below to log your first entry.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(
                    color: inkSoft,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          )
        else if (entries.isEmpty)
          GlassCard(
            frosted: false,
            accent: widget.accent,
            theme: widget.theme,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Nothing matches these filters.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(color: inkSoft, fontSize: 14),
                ),
              ),
            ),
          ),
      ],
    );

    return SafeArea(
      top: false,
      child: Stack(
        children: [
          CustomScrollView(
            physics: kLightScrollPhysics,
            // A little pre-build runway for smooth scrolling; card
            // heights vary (notes/tags/voice), so no fixed extent.
            scrollCacheExtent: const ScrollCacheExtent.pixels(500),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                sliver: SliverToBoxAdapter(child: header),
              ),
              if (entries.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final MoodLogEntry entry = entries[index];
                        return Padding(
                          key: ValueKey<String>(entry.id),
                          padding: const EdgeInsets.only(bottom: 14),
                          child: RepaintBoundary(
                            child: _EntryCard(
                              entry: entry,
                              accent: widget.accent,
                              theme: widget.theme,
                              temperatureUnit: widget.temperatureUnit,
                              voicePlayer: _voicePlayer,
                              noteExpanded: _expandedNoteIds.contains(entry.id),
                              onToggleNote: () => setState(() {
                                if (!_expandedNoteIds.remove(entry.id)) {
                                  _expandedNoteIds.add(entry.id);
                                }
                              }),
                              onTap: () => _openEntrySheet(entry: entry),
                              onDelete: () => _deleteWithUndo(entry),
                            ),
                          ),
                        );
                      },
                      childCount: entries.length,
                      addAutomaticKeepAlives: false,
                      // Each card has its own explicit boundary above.
                      addRepaintBoundaries: false,
                      findChildIndexCallback: (Key key) {
                        if (key is ValueKey<String>) {
                          return entryIndexById[key.value];
                        }
                        return null;
                      },
                    ),
                  ),
                ),
              const SliverToBoxAdapter(
                // Room for the FAB + the bottom nav.
                child: SizedBox(height: 96),
              ),
            ],
          ),
          Positioned(
            right: 20,
            bottom: 24,
            child: FloatingActionButton.extended(
              onPressed: () => _openEntrySheet(),
              backgroundColor: _filledAccent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  'Log Mood Entry',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // (i) header button — the how-it-works sheet. The header
  // subtitle and the empty-state "tap a mood on Home" hint moved
  // here, so the screen itself stays clean and visual.
  void _showLogInfo() {
    showInfoSheet(
      context: context,
      title: 'How Mood Logging Works',
      subtitle: 'Every moment, with its weather.',
      theme: widget.theme,
      accent: widget.accent,
      sections: const <InfoSheetSection>[
        InfoSheetSection(
          icon: Icons.home_outlined,
          heading: 'Auto-logging from Home',
          body:
              'Tapping a mood orb on Home logs one auto entry for '
              'today, with the live weather snapshot attached. '
              'Tapping a different mood later the same day updates '
              'that one entry — you never get two auto entries for '
              'one day.',
        ),
        InfoSheetSection(
          icon: Icons.edit_outlined,
          heading: 'Intensity, notes & tags',
          body:
              'Use the + button to add an entry, or tap any card '
              'to edit it. Set an intensity from 1 to 10 (Mild 1–3, '
              'Moderate 4–7, Intense 8–10), add context tags and a '
              'journal note. Editing keeps the entry’s own weather '
              'snapshot. You can also record a voice note of up to '
              '30 seconds — it stays on this device only, is never '
              'synced, and plays back from the card.',
        ),
        InfoSheetSection(
          icon: Icons.calendar_month_outlined,
          heading: 'Calendar & filters',
          body:
              'Tap a day in the calendar strip to see only that '
              'day’s entries — the dots under each date show which '
              'moods were logged that day. Search finds words in '
              'notes and tags, and the chips filter by mood or show '
              'entries with notes only.',
        ),
        InfoSheetSection(
          icon: Icons.delete_outline,
          heading: 'Swipe to delete',
          body:
              'Swipe any entry card left to delete it. A snackbar '
              'lets you undo the delete right away.',
        ),
        InfoSheetSection(
          icon: Icons.local_fire_department,
          heading: 'Streak',
          body:
              'Your streak counts consecutive days with at least '
              'one entry, counted back from today — or from '
              'yesterday, if today isn’t logged yet.',
        ),
      ],
    );
  }

  Widget _title(Color ink, Color inkSoft) {
    // Title centred with the (i) info button top-right (the 40px
    // spacer on the left keeps it visually centred, same as the
    // entry-sheet header). No subtitle — the explanation lives in
    // the info sheet now.
    return Row(
      children: [
        const SizedBox(width: 40),
        Expanded(
          child: Text(
            'Your Mood Log',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppFonts.jakarta(
              color: _headerColor,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              shadows: _headerShadow,
            ),
          ),
        ),
        InfoButton(onPressed: _showLogInfo, ink: ink, theme: widget.theme),
      ],
    );
  }

  Widget _headerCard(
    Color ink,
    Color inkSoft,
    Color inkFaint,
    int streak,
    int total,
  ) {
    return GlassCard(
      accent: widget.accent,
      theme: widget.theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _Stat(
                  icon: Icons.local_fire_department,
                  iconColor: _isDarkScene
                      ? const Color(0xFFFF8A3C)
                      : const Color(0xFFC25E10),
                  label: 'Current Streak',
                  value: streak == 1 ? '1 Day' : '$streak Days',
                  ink: ink,
                  inkSoft: inkSoft,
                ),
              ),
              Expanded(
                child: _Stat(
                  icon: Icons.history_outlined,
                  iconColor: _accentMark,
                  label: 'Total Entries',
                  value: '$total',
                  ink: ink,
                  inkSoft: inkSoft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: inkSoft.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
            ),
            child: TextField(
              controller: _searchController,
              cursorColor: ink,
              onChanged: _onSearchChanged,
              style: AppFonts.jakarta(color: ink, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Search notes & tags…',
                hintStyle: AppFonts.jakarta(color: inkFaint, fontSize: 14),
                prefixIcon: Icon(Icons.search, color: inkSoft),
                suffixIcon: _searchText.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.clear, color: inkSoft),
                        onPressed: _clearSearch,
                      ),
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sampleRow(Color inkSoft) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Showing sample data to explore the log.',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jakarta(color: inkSoft, fontSize: 12),
          ),
        ),
        const SizedBox(width: 8),
        // Solid filled pill (v1.8.0): the old plain red text
        // button washed out against the glass/scene background.
        // A solid crimson fill + white bold text + shadow reads
        // clearly on bright and dark mood backgrounds alike.
        Flexible(
          child: Material(
            color: Colors.transparent,
            child: Ink(
              decoration: BoxDecoration(
                color: const Color(0xFFC62828),
                borderRadius: BorderRadius.circular(999),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _removeSamples,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Remove sample data',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _monthSwitcher(Color ink, Color inkSoft) {
    final String label =
        '${_months[_displayMonth.month - 1]} ${_displayMonth.year}';
    final bool isCurrentMonth =
        _displayMonth.year == DateTime.now().year &&
        _displayMonth.month == DateTime.now().month;
    return Row(
      children: [
        IconButton(
          onPressed: () => setState(() {
            _displayMonth = DateTime(
              _displayMonth.year,
              _displayMonth.month - 1,
            );
          }),
          icon: Icon(Icons.chevron_left, color: _headerColor),
        ),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              textAlign: TextAlign.center,
              style: AppFonts.jakarta(
                color: _headerColor,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                shadows: _headerShadow,
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: () => setState(() {
            _displayMonth = DateTime(
              _displayMonth.year,
              _displayMonth.month + 1,
            );
          }),
          icon: Icon(Icons.chevron_right, color: _headerColor),
        ),
        if (_selectedDay != null)
          TextButton(
            onPressed: () => setState(() {
              _selectedDay = null;
              _expandedNoteIds.clear();
            }),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'All dates',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(
                color: _headerColor,
                shadows: _headerShadow,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (!isCurrentMonth)
          TextButton(
            onPressed: () => setState(() {
              _displayMonth = DateTime(
                DateTime.now().year,
                DateTime.now().month,
              );
            }),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Today',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.jakarta(
                color: _headerColor,
                shadows: _headerShadow,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }

  Widget _calendarStrip(
    Color ink,
    Color inkSoft,
    Map<String, List<Mood>> moodsByDay,
  ) {
    final DateTime today = MoodLogService.dayOf(DateTime.now());
    final int daysInMonth = DateTime(
      _displayMonth.year,
      _displayMonth.month + 1,
      0,
    ).day;
    // Moods per day come from MoodLogService's cached map
    // (v1.15.0) — no full-entry rescan on every build.
    final double textScale = MediaQuery.textScalerOf(context).scale(1);
    return SizedBox(
      // 76px at the normal scale; grows with the capped font
      // scale so weekday/date/dots never clip vertically.
      height: 62 + 14 * textScale,
      child: ListView.builder(
        physics: kLightScrollPhysics,
        scrollDirection: Axis.horizontal,
        itemCount: daysInMonth,
        itemBuilder: (context, i) {
          final DateTime day = DateTime(
            _displayMonth.year,
            _displayMonth.month,
            i + 1,
          );
          final bool isToday = day == today;
          final bool isSelected =
              _selectedDay != null &&
              MoodLogService.dayOf(_selectedDay!) == day;
          final List<Mood> moods =
              moodsByDay[MoodLogService.dateKey(day)] ?? <Mood>[];
          return GestureDetector(
            onTap: () => setState(() {
              _selectedDay = isSelected ? null : day;
              _expandedNoteIds.clear();
            }),
            child: Container(
              width: 52,
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? _filledAccent
                    : inkSoft.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isToday && !isSelected
                      ? _accentMark
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _weekdays[day.weekday - 1],
                      maxLines: 1,
                      softWrap: false,
                      style: AppFonts.jakarta(
                        color: isSelected ? Colors.white : inkSoft,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${day.day}',
                      maxLines: 1,
                      softWrap: false,
                      style: AppFonts.jakarta(
                        color: isSelected ? Colors.white : ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final Mood m in moods.take(3))
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected
                                ? Colors.white
                                : MoodTheme.byMood[m]!.filledOrb,
                          ),
                        ),
                      if (moods.isEmpty) const SizedBox(width: 6, height: 6),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _filterChips(Color ink) {
    final List<({String label, Mood? mood, bool notesOnly})> chips =
        <({String label, Mood? mood, bool notesOnly})>[
          (label: 'All', mood: null, notesOnly: false),
          for (final Mood m in Mood.values)
            (label: m.labelRoman, mood: m, notesOnly: false),
          (label: 'With Notes Only', mood: null, notesOnly: true),
        ];
    return SingleChildScrollView(
      physics: kLightScrollPhysics,
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final chip in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _FilterChip(
                label: chip.label,
                selected: chip.notesOnly
                    ? _notesOnly
                    : (chip.mood == null
                          ? _moodFilter == null && !_notesOnly
                          : _moodFilter == chip.mood),
                color: chip.mood == null
                    ? _filledAccent
                    : MoodTheme.byMood[chip.mood]!.filledOrb,
                ink: ink,
                theme: widget.theme,
                onTap: () => setState(() {
                  if (chip.notesOnly) {
                    _notesOnly = !_notesOnly;
                  } else {
                    _moodFilter = _moodFilter == chip.mood ? null : chip.mood;
                    if (chip.mood == null) _moodFilter = null;
                  }
                  _expandedNoteIds.clear();
                }),
              ),
            ),
        ],
      ),
    );
  }
}

/// Entry-sheet context tag chip (v1.12.1) — custom opaque chip
/// replacing FilterChip, whose translucent background painted
/// over Material's light canvas instead of the sheet (near-white
/// pill + white label on the dark sheet). Same pill shape/size.
class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.selected,
    required this.darkSheet,
    required this.ink,
    required this.selectedColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool darkSheet;
  final Color ink;

  /// Selected mood's filledOrb (white label ≥4.8:1).
  final Color selectedColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fill = selected
        ? selectedColor
        : darkSheet
        ? const Color(0xFF323546)
        : const Color(0xFFF0F0F1);
    final Color labelColor = selected
        ? Colors.white
        : (darkSheet ? Colors.white : ink);
    final Color border = selected
        ? Colors.transparent
        : darkSheet
        ? Colors.white.withValues(alpha: 0.28)
        : ink.withValues(alpha: 0.25);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: fill,
        shape: StadiumBorder(side: BorderSide(color: border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  const Icon(Icons.check, color: Colors.white, size: 16),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jakarta(
                      color: labelColor,
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.ink,
    required this.inkSoft,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final Color ink;
  final Color inkSoft;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: iconColor, size: 26),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            softWrap: false,
            style: AppFonts.jakarta(
              color: ink,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: AppFonts.jakarta(color: inkSoft, fontSize: 12),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.color,
    required this.ink,
    required this.theme,
    required this.onTap,
  });

  final String label;
  final bool selected;

  /// Opaque deepened fill for the selected state (filledAccent /
  /// filledOrb — white label ≥4.8:1, v1.12.1).
  final Color color;
  final Color ink;
  final MoodTheme? theme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Unselected: theme chip glass with alpha boosted +0.30 (the
    // old hardcoded white 0.35 washed out on dark scenes and the
    // ink label vanished on bright artwork).
    final Color chipBase =
        theme?.chipFill ?? Colors.white.withValues(alpha: 0.35);
    final double boosted = chipBase.a + 0.30;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? color
              : chipBase.withValues(alpha: boosted > 0.92 ? 0.92 : boosted),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? Colors.transparent
                : theme?.chipBorder ?? Colors.white.withValues(alpha: 0.6),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppFonts.jakarta(
            color: selected ? Colors.white : ink,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// Small orb image with the gradient fallback (same pattern as
/// [MoodOrb], without the float animation — used in cards and in
/// the entry sheet).
class _MiniOrb extends StatelessWidget {
  const _MiniOrb({required this.mood, required this.size});

  final Mood mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    final MoodTheme orbTheme = MoodTheme.byMood[mood]!;
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        MoodOrb.assetFor(mood),
        width: size,
        height: size,
        fit: BoxFit.contain,
        // v1.8.0 perf: decode at display size.
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.35, -0.4),
              radius: 0.95,
              colors: [
                Colors.white.withValues(alpha: 0.9),
                orbTheme.orbGlow.withValues(alpha: 0.75),
                orbTheme.orbBase,
              ],
              stops: const [0.0, 0.35, 1.0],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.65),
              width: 1.5,
            ),
          ),
          child: Icon(mood.icon, color: orbTheme.filledOrb, size: size * 0.4),
        ),
      ),
    );
  }
}

/// One rich timeline card: orb, mood + intensity, exact date/time,
/// live weather badge, context tags, journal note, Sample badge.
/// Swipe left to delete (with Undo); tap to edit. A voice note
/// (v1.6.0) plays back from the card through the shared player.
class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.accent,
    required this.theme,
    required this.temperatureUnit,
    required this.voicePlayer,
    required this.noteExpanded,
    required this.onToggleNote,
    required this.onTap,
    required this.onDelete,
  });

  final MoodLogEntry entry;
  final Color accent;
  final MoodTheme? theme;
  final TemperatureUnit temperatureUnit;

  /// The Log page's ONE voice-note player (v1.6.0).
  final VoiceNotePlayer voicePlayer;

  /// Long-note expanded state, owned by LogScreenState and keyed
  /// by entry id (v1.15.0).
  final bool noteExpanded;
  final VoidCallback onToggleNote;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _timeLabel(DateTime ts) {
    final int hour12 = ts.hour % 12 == 0 ? 12 : ts.hour % 12;
    final String amPm = ts.hour < 12 ? 'AM' : 'PM';
    final String mm = ts.minute.toString().padLeft(2, '0');
    return '$hour12:$mm $amPm';
  }

  String _dateLabel(DateTime ts) {
    final DateTime today = MoodLogService.dayOf(DateTime.now());
    final DateTime yesterday = today.subtract(const Duration(days: 1));
    final DateTime day = MoodLogService.dayOf(ts);
    if (day == today) return 'Today • ${_timeLabel(ts)}';
    if (day == yesterday) return 'Yesterday • ${_timeLabel(ts)}';
    return '${ts.day} ${_months[ts.month - 1]} • ${_timeLabel(ts)}';
  }

  @override
  Widget build(BuildContext context) {
    final Color ink = theme?.textPrimary ?? MoodTheme.ink;
    final Color inkSoft = theme?.textSecondary ?? MoodTheme.inkSoft;
    final MoodTheme moodTheme = MoodTheme.byMood[entry.mood]!;
    final String weatherLabel =
        entry.hasWeather && entry.temperatureC != null && entry.city != null
        ? '${temperatureUnit.format(entry.temperatureC!)} '
              '${entry.city} • ${entry.weatherCondition!.label}'
              '${(entry.isDay == false && (entry.weatherCondition == WeatherCondition.clear || entry.weatherCondition == WeatherCondition.partlyCloudy)) ? ' Night' : ''}'
        : '';

    return Dismissible(
      key: ValueKey<String>(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: const Color(0xFFC62828),
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 28),
      ),
      onDismissed: (_) => onDelete(),
      child: GestureDetector(
        onTap: onTap,
        child: GlassCard(
          frosted: false,
          accent: accent,
          theme: theme,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _MiniOrb(mood: entry.mood, size: 56),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.mood.labelRoman,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.jakarta(
                                  color: ink,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (entry.isSample)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: inkSoft.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Sample',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.jakarta(
                                    color: ink,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _dateLabel(entry.timestamp),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(color: inkSoft, fontSize: 13),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entry.mood.feeling,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(color: inkSoft, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (entry.intensity != null) ...[
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 112),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: moodTheme.orbBase.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${entry.intensity}/10 • '
                            '${entry.intensityLabelText}',
                            maxLines: 1,
                            softWrap: false,
                            style: AppFonts.jakarta(
                              color: ink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (weatherLabel.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: inkSoft.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      WeatherConditionIcon(
                        condition: entry.weatherCondition!,
                        isDay: entry.isDay ?? true,
                        size: 22,
                        color: ink,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          weatherLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(
                            color: ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (entry.tags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final String tag in entry.tags)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: moodTheme.orbBase.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          tag,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(
                            color: ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (entry.note.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                _ExpandableNote(
                  note: entry.note,
                  expanded: noteExpanded,
                  ink: ink,
                  accent: (theme?.isDarkScene ?? false)
                      ? accent
                      : (theme?.filledAccent ?? accent),
                  onToggle: onToggleNote,
                ),
              ],
              if (entry.hasVoiceNote) ...[
                const SizedBox(height: 12),
                _VoiceNoteRow(
                  player: voicePlayer,
                  path: entry.voiceNotePath!,
                  seconds: entry.voiceNoteDurationSec ?? 0,
                  accent: moodTheme.filledOrb,
                  ink: ink,
                  inkSoft: inkSoft,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Long journal note on a timeline card (v1.15.0): collapsed to
/// three lines with ellipsis, with Show more / Show less only
/// when the note actually overflows at the card's real width and
/// text scale. The toggle is a nested tap target, so it never
/// opens the entry editor. AnimatedSize is cheap here because
/// the lazy list only builds visible cards.
class _ExpandableNote extends StatelessWidget {
  const _ExpandableNote({
    required this.note,
    required this.expanded,
    required this.ink,
    required this.accent,
    required this.onToggle,
  });

  final String note;
  final bool expanded;
  final Color ink;
  final Color accent;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = AppFonts.jakarta(
      color: ink,
      fontSize: 14,
      height: 1.45,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final TextPainter painter = TextPainter(
          text: TextSpan(text: note, style: style),
          maxLines: 3,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final bool overflows = painter.didExceedMaxLines;
        painter.dispose();
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                note,
                maxLines: expanded ? null : 3,
                overflow: expanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: style,
              ),
              if (overflows) ...[
                const SizedBox(height: 4),
                Semantics(
                  button: true,
                  label: expanded ? 'Show less' : 'Show more',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onToggle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              expanded ? 'Show less' : 'Show more',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.jakarta(
                                color: accent,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(
                            expanded
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            color: accent,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Voice-note recorder inside the entry sheet (v1.6.0).
///
/// Three states: idle (mic button + "Record Voice Note (up to
/// 30s)"), recording (animated soundwave + live timer, stops
/// itself at 30s), recorded (length + delete to re-record).
///
/// A denied mic permission shows a plain message under the
/// button and never crashes. Deleting a recorded note here only
/// clears the reference — the file is left alone, so closing the
/// sheet without saving can never orphan an entry that still
/// points at a deleted file (a re-record overwrites the same
/// file, and a confirmed entry delete removes it).
/// v1.10.4 — plain handle the sheet's Save button uses to
/// collect a still-running take. Replaces a GlobalKey on the
/// recorder row (see the note in _openEntrySheet).
class _VoiceNoteRecorderController {
  Future<void> Function()? _stopIfRecording;

  Future<void> stopIfRecording() async {
    await _stopIfRecording?.call();
  }
}

class _VoiceNoteRecorderRow extends StatefulWidget {
  const _VoiceNoteRecorderRow({
    required this.controller,
    required this.entryId,
    required this.initialPath,
    required this.initialSeconds,
    required this.accent,
    required this.danger,
    required this.ink,
    required this.inkSoft,
    required this.onChanged,
  });

  final _VoiceNoteRecorderController controller;
  final String entryId;
  final String? initialPath;
  final int initialSeconds;

  /// Selected mood's filledOrb (v1.12.1) — mic circle fill,
  /// soundwave bars, recorded-state icon.
  final Color accent;

  /// Scene-aware danger colour (theme.dangerText) — recording
  /// dot/stop + delete icon.
  final Color danger;
  final Color ink;
  final Color inkSoft;

  /// Called with the note's path + length (or null / 0 when the
  /// note is cleared). The sheet stores these and saves them
  /// with the entry.
  final void Function(String? path, int seconds) onChanged;

  @override
  State<_VoiceNoteRecorderRow> createState() => _VoiceNoteRecorderRowState();
}

class _VoiceNoteRecorderRowState extends State<_VoiceNoteRecorderRow>
    with SingleTickerProviderStateMixin {
  late final VoiceNoteRecorder _recorder;
  late final AnimationController _waveController;

  String? _path;
  int _seconds = 0;
  bool _denied = false;
  bool _failed = false;
  String? _hint;

  @override
  void initState() {
    super.initState();
    _path = widget.initialPath;
    _seconds = widget.initialSeconds;
    _recorder = VoiceNoteRecorder();
    _recorder.onAutoStop = () {
      // The 30s cap stopped the take: collect it like a manual
      // stop (the result carries the full 30 seconds).
      unawaited(_stop());
    };
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    // v1.13.0: wave animates only while recording and not
    // scrolling (was repeating forever, even idle in the sheet).
    _recorder.recording.addListener(_syncWave);
    scrollActiveNotifier.addListener(_syncWave);
    widget.controller._stopIfRecording = stopIfRecording;
  }

  @override
  void dispose() {
    // Detach every callback before teardown so nothing can call
    // back into this row (or the sheet) while it is deactivating.
    widget.controller._stopIfRecording = null;
    _recorder.recording.removeListener(_syncWave);
    scrollActiveNotifier.removeListener(_syncWave);
    _recorder.onAutoStop = null;
    _waveController.dispose();
    unawaited(_recorder.dispose());
    super.dispose();
  }

  bool _busy = false;

  void _syncWave() {
    if (!mounted) return;
    if (_recorder.recording.value && !scrollActiveNotifier.value) {
      if (!_waveController.isAnimating) _waveController.repeat();
    } else {
      _waveController.stop();
    }
  }

  Future<void> _start() async {
    // v1.10.4 — ignore taps while a start/stop is in flight: a
    // double-tap used to race two native recorder starts.
    if (_busy) return;
    _busy = true;
    setState(() {
      _denied = false;
      _failed = false;
      _hint = null;
    });
    final VoiceNoteStart result = await _recorder.start(widget.entryId);
    _busy = false;
    if (!mounted) return;
    switch (result) {
      case VoiceNoteStart.started:
        break;
      case VoiceNoteStart.denied:
        setState(() => _denied = true);
      case VoiceNoteStart.error:
        setState(() => _failed = true);
    }
  }

  Future<void> _stop() async {
    if (_busy) return;
    _busy = true;
    final VoiceNoteResult? result = await _recorder.stop();
    _busy = false;
    if (!mounted) return;
    if (result == null) {
      // Sub-second tap, or the take did not capture (v1.10.3
      // file validation): nothing was kept either way.
      setState(
        () => _hint = 'Recording too short or didn’t capture — try again.',
      );
      return;
    }
    setState(() {
      _path = result.path;
      _seconds = result.seconds;
      _hint = null;
    });
    widget.onChanged(_path, _seconds);
  }

  /// v1.10.2 — Save calls this first: a take still recording is
  /// stopped and collected (path reported via onChanged) so the
  /// entry is saved WITH its voice note instead of silently
  /// without it.
  Future<void> stopIfRecording() async {
    if (_recorder.recording.value) await _stop();
  }

  void _clear() {
    setState(() {
      _path = null;
      _seconds = 0;
      _hint = null;
    });
    widget.onChanged(null, 0);
  }

  String _elapsedLabel(Duration elapsed) {
    final int total = elapsed.inSeconds;
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: widget.inkSoft.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: _recorder.recording,
            builder: (context, recording, _) {
              if (recording) return _recordingRow();
              if (_path != null) return _recordedRow();
              return _idleRow();
            },
          ),
          if (_denied) ...[
            const SizedBox(height: 8),
            Text(
              'Microphone is off — allow it in your phone settings '
              'to record voice notes.',
              style: AppFonts.jakarta(
                color: widget.inkSoft,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
          if (_failed) ...[
            const SizedBox(height: 8),
            Text(
              'Couldn’t start recording — the microphone may be '
              'in use by another app (like a call). End it and '
              'tap record again.',
              style: AppFonts.jakarta(
                color: widget.inkSoft,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
          if (_hint != null) ...[
            const SizedBox(height: 8),
            Text(
              _hint!,
              style: AppFonts.jakarta(
                color: widget.inkSoft,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _idleRow() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _start,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.accent,
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.mic, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Record Voice Note (up to 30s)',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: widget.ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Private — stays on this device only.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: widget.inkSoft,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _recordingRow() {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.danger,
          ),
        ),
        const SizedBox(width: 10),
        _Soundwave(
          controller: _waveController,
          level: _recorder.level,
          color: widget.accent,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ValueListenableBuilder<Duration>(
            valueListenable: _recorder.elapsed,
            builder: (context, elapsed, _) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${_elapsedLabel(elapsed)} / 0:30',
                maxLines: 1,
                softWrap: false,
                style: AppFonts.jakarta(
                  color: widget.ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: _stop,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.danger.withValues(alpha: 0.15),
            ),
            alignment: Alignment.center,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                color: widget.danger,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _recordedRow() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.accent.withValues(alpha: 0.18),
          ),
          alignment: Alignment.center,
          child: Icon(Icons.mic, color: widget.accent, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Voice note • ${formatVoiceSeconds(_seconds)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jakarta(
                  color: widget.ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              GestureDetector(
                onTap: _start,
                child: Text(
                  'Tap to re-record',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: widget.inkSoft,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _clear,
          tooltip: 'Delete voice note',
          icon: Icon(Icons.delete_outline, color: widget.danger),
        ),
      ],
    );
  }
}

/// Animated soundwave: 7 bars whose heights follow the live mic
/// level, with a gentle idle sway so the row always feels alive
/// while recording.
class _Soundwave extends StatelessWidget {
  const _Soundwave({
    required this.controller,
    required this.level,
    required this.color,
  });

  final AnimationController controller;
  final ValueNotifier<double> level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[controller, level]),
      builder: (context, _) {
        final double t = controller.value * 2 * math.pi;
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (int i = 0; i < 7; i++)
              Container(
                width: 3,
                height:
                    6 +
                    (10 + level.value * 16) *
                        (0.5 + 0.5 * math.sin(t + i * 0.9)),
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Voice-note playback row on a timeline card (v1.6.0).
///
/// Play / pause comes ONLY from the shared player's stream state
/// (see [VoiceNotePlayer]) — the icon shows pause exactly while
/// this note is the one playing, and play otherwise. A missing
/// file says so plainly instead of crashing.
class _VoiceNoteRow extends StatelessWidget {
  const _VoiceNoteRow({
    required this.player,
    required this.path,
    required this.seconds,
    required this.accent,
    required this.ink,
    required this.inkSoft,
  });

  final VoiceNotePlayer player;
  final String path;
  final int seconds;
  final Color accent;
  final Color ink;
  final Color inkSoft;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        player.playing,
        player.currentPath,
        player.loading,
        player.loadingPath,
      ]),
      builder: (context, _) {
        final bool isThis = player.currentPath.value == path;
        final bool isPlaying = isThis && player.playing.value;
        final bool isLoading =
            player.loading.value && player.loadingPath.value == path;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final VoiceNoteToggle result = await player.toggle(path);
            if (!context.mounted) return;
            // v1.10.3 — say exactly what happened: a missing
            // file and an unplayable file are different problems
            // with different fixes. A tap during loading is
            // ignored silently (the spinner already says why).
            final String? message = switch (result) {
              VoiceNoteToggle.missing =>
                'Voice note file is no longer on this device.',
              VoiceNoteToggle.failed =>
                'Could not play this voice note. '
                    'Try recording a new one.',
              _ => null,
            };
            if (message != null) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(message)));
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                  ),
                  alignment: Alignment.center,
                  child: isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          isPlaying ? Icons.pause : Icons.play_arrow,
                          color: Colors.white,
                          size: 20,
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Voice note',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jakarta(
                          color: ink,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      // v1.15.0 — elapsed seconds counting up
                      // (0:03 / 0:12). Only this label listens to
                      // the position/duration notifiers, inside
                      // its own repaint boundary, so the card and
                      // list never rebuild per second.
                      RepaintBoundary(
                        child: ListenableBuilder(
                          listenable: Listenable.merge(<Listenable>[
                            player.positionSeconds,
                            player.durationSeconds,
                          ]),
                          builder: (context, _) {
                            final int total = isThis
                                ? (player.durationSeconds.value ?? seconds)
                                : seconds;
                            final int elapsed = isThis
                                ? player.positionSeconds.value
                                : 0;
                            final String time = total > 0
                                ? '${formatVoiceSeconds(elapsed)} / '
                                      '${formatVoiceSeconds(total)}'
                                : formatVoiceSeconds(elapsed);
                            final String label;
                            if (isLoading) {
                              label = 'Loading… • $time';
                            } else if (isPlaying) {
                              label = 'Playing • $time';
                            } else if (isThis) {
                              // v1.15.1 — this note is loaded and
                              // held (completion clears currentPath),
                              // so it is Paused even inside the
                              // first second (elapsed still 0).
                              label = 'Paused • $time';
                            } else {
                              label =
                                  'Tap to listen • '
                                  '${formatVoiceSeconds(total)}';
                            }
                            return Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppFonts.jakarta(
                                color: inkSoft,
                                fontSize: 12,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.mic_none_outlined, color: inkSoft, size: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}
