import 'dart:async';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/friends_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/profile_avatar.dart';

/// Profile page (v1.21.0): WhatsApp-style — big profile picture,
/// name, @username, current mood + status line as read-only info,
/// then one row per detail. Text fields only appear inside the
/// edit sheet for the row that was tapped; nothing is an
/// always-visible form.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.friendsService,
    required this.theme,
    required this.currentMood,
    required this.initialProfile,
  });

  final FriendsService friendsService;
  final MoodTheme theme;

  /// Mood picked on Home — saving profile details re-publishes it.
  final Mood currentMood;

  final FriendProfile initialProfile;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late FriendProfile _profile;
  bool _photoBusy = false;
  bool _savingToggle = false;

  FriendsService get _service => widget.friendsService;
  MoodTheme get _theme => widget.theme;

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String get _visibilityLabel {
    switch (_profile.moodVisibility) {
      case 'everyone':
        return 'Everyone';
      case 'nobody':
        return 'Nobody';
      default:
        return 'Friends';
    }
  }

  /// Saves the full profile with [changes] applied on top of the
  /// current values, then re-publishes the Home mood so friends
  /// see a fresh status.
  Future<FriendProfile> _save({
    String? username,
    String? displayName,
    String? moodNote,
    String? moodVisibility,
    bool? notifyMoodChanges,
  }) async {
    final FriendProfile saved = await _service.saveMyProfile(
      username: username ?? _profile.username ?? '',
      displayName: displayName ?? _profile.displayName ?? '',
      moodVisibility: moodVisibility ?? _profile.moodVisibility,
      notifyMoodChanges: notifyMoodChanges ?? _profile.notifyMoodChanges,
      moodNote: moodNote ?? _profile.moodNote ?? '',
    );
    await _service.updateMoodStatus(
      widget.currentMood,
      moodNote: saved.moodNote ?? '',
    );
    // updateMoodStatus changed current_mood server-side; reflect
    // it locally so the header mood stays truthful.
    final FriendProfile refreshed = await _service.myProfile();
    if (mounted) setState(() => _profile = refreshed);
    return refreshed;
  }

  // ---------------------------------------------------------------
  // Profile picture
  // ---------------------------------------------------------------

  Future<void> _photoOptions() async {
    final bool hasPhoto =
        _profile.avatarUrl != null && _profile.avatarUrl!.isNotEmpty;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _sheetShell(
          sheetContext,
          title: 'Profile picture',
          children: [
            _sheetOption(
              icon: Icons.photo_library_outlined,
              label: 'Choose from gallery',
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_pickPhoto(ImageSource.gallery));
              },
            ),
            _sheetOption(
              icon: Icons.photo_camera_outlined,
              label: 'Take a photo',
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_pickPhoto(ImageSource.camera));
              },
            ),
            if (hasPhoto)
              _sheetOption(
                icon: Icons.delete_outline,
                label: 'Remove photo',
                destructive: true,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_removePhoto());
                },
              ),
          ],
        );
      },
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final XFile? picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (picked == null) return; // User cancelled — no message.
      setState(() => _photoBusy = true);
      final Uint8List bytes = await picked.readAsBytes();
      final String name = picked.name;
      final String ext = name.contains('.') ? name.split('.').last : 'jpg';
      final FriendProfile saved = await _service.uploadAvatar(
        bytes,
        fileExtension: ext,
      );
      if (!mounted) return;
      setState(() => _profile = saved);
      _showMessage('Profile picture updated.');
    } on FriendsException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('That photo could not be opened. Try another one.');
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => _photoBusy = true);
    try {
      final FriendProfile saved = await _service.removeAvatar();
      if (!mounted) return;
      setState(() => _profile = saved);
      _showMessage('Profile picture removed.');
    } on FriendsException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  // ---------------------------------------------------------------
  // Edit sheets (fields exist only while editing)
  // ---------------------------------------------------------------

  Widget _sheetShell(
    BuildContext sheetContext, {
    required String title,
    required List<Widget> children,
  }) {
    final MoodTheme theme = _theme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
      ),
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        decoration: BoxDecoration(
          color: theme.isDarkScene
              ? const Color(0xFF1B1E2E)
              : const Color(0xFFF7F3EE),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.textFaint,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: AppFonts.jakarta(
                color: theme.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _sheetOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final MoodTheme theme = _theme;
    final Color color = destructive ? const Color(0xFFD64545) : theme.accent;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: AppFonts.jakarta(
                  color: theme.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editTextField({
    required String title,
    required String label,
    required String initialValue,
    String? hint,
    String? helper,
    String? prefix,
    int? maxLength,
    bool requireValue = false,
    required Future<void> Function(String value) onSave,
  }) async {
    final TextEditingController controller = TextEditingController(
      text: initialValue,
    );
    bool saving = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final MoodTheme theme = _theme;
            Future<void> submit() async {
              final String value = controller.text.trim();
              if (requireValue && value.isEmpty) {
                _showMessage('$label cannot be empty.');
                return;
              }
              setSheetState(() => saving = true);
              try {
                await onSave(value);
                if (sheetContext.mounted) {
                  Navigator.of(sheetContext).pop();
                }
                _showMessage('$label saved.');
              } on FriendsException catch (e) {
                _showMessage(e.message);
                setSheetState(() => saving = false);
              }
            }

            return _sheetShell(
              sheetContext,
              title: title,
              children: [
                TextField(
                  controller: controller,
                  autofocus: true,
                  maxLength: maxLength,
                  autocorrect: prefix == null,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => unawaited(submit()),
                  style: AppFonts.jakarta(color: theme.textPrimary),
                  decoration: InputDecoration(
                    labelText: label,
                    hintText: hint,
                    helperText: helper,
                    prefixText: prefix,
                    labelStyle: AppFonts.jakarta(color: theme.textSecondary),
                    hintStyle: AppFonts.jakarta(color: theme.textFaint),
                    helperStyle: AppFonts.jakarta(
                      color: theme.textFaint,
                      fontSize: 12,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: theme.textPrimary.withValues(alpha: 0.25),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: theme.accent, width: 1.6),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: saving
                            ? null
                            : () => Navigator.of(sheetContext).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: saving ? null : () => unawaited(submit()),
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.filledAccent,
                        ),
                        child: Text(saving ? 'Saving…' : 'Save'),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
  }

  Future<void> _editVisibility() async {
    const List<(String, String, String)> options = <(String, String, String)>[
      ('friends', 'Friends', 'Only accepted friends see my mood.'),
      ('everyone', 'Everyone', 'Anyone signed in can see my mood.'),
      ('nobody', 'Nobody', 'My mood stays private.'),
    ];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final MoodTheme theme = _theme;
        return _sheetShell(
          sheetContext,
          title: 'Who can see my mood?',
          children: [
            for (final (String value, String label, String sub) in options)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  if (value == _profile.moodVisibility) return;
                  try {
                    await _save(moodVisibility: value);
                    _showMessage('Mood visibility: $label.');
                  } on FriendsException catch (e) {
                    _showMessage(e.message);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        _profile.moodVisibility == value
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: theme.accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: AppFonts.jakarta(
                                color: theme.textPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              sub,
                              style: AppFonts.jakarta(
                                color: theme.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _toggleNotify(bool value) async {
    setState(() => _savingToggle = true);
    try {
      await _save(notifyMoodChanges: value);
    } on FriendsException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _savingToggle = false);
    }
  }

  // ---------------------------------------------------------------
  // Layout
  // ---------------------------------------------------------------

  Widget _profileRow({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    final MoodTheme theme = _theme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, color: theme.accent, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppFonts.jakarta(
                      color: theme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: AppFonts.jakarta(
                      color: theme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            trailing ??
                Icon(Icons.edit_outlined, color: theme.textFaint, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _divider() {
    return Divider(
      height: 1,
      indent: 36,
      color: _theme.textPrimary.withValues(alpha: 0.10),
    );
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = _theme;
    final FriendProfile profile = _profile;
    final Mood sharedMood = profile.currentMood ?? widget.currentMood;
    final String statusLine = (profile.moodNote ?? '').trim();
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              theme.gradientTop,
              theme.gradientMiddle,
              theme.gradientBottom,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: theme.headerTextColor),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(profile),
                  ),
                  Text(
                    'Profile',
                    style: AppFonts.jakarta(
                      color: theme.headerTextColor,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 40),
                  children: [
                    Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          GestureDetector(
                            onTap: _photoBusy ? null : _photoOptions,
                            child: ProfileAvatar(
                              profile: profile,
                              size: 118,
                              fallbackMood: widget.currentMood,
                            ),
                          ),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: GestureDetector(
                              onTap: _photoBusy ? null : _photoOptions,
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: theme.filledAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2.5,
                                  ),
                                ),
                                child: _photoBusy
                                    ? const Padding(
                                        padding: EdgeInsets.all(9),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.photo_camera,
                                        color: Colors.white,
                                        size: 19,
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      profile.displayLabel,
                      textAlign: TextAlign.center,
                      style: AppFonts.jakarta(
                        color: theme.textPrimary,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      profile.username == null
                          ? 'No username yet — tap below to set one'
                          : '@${profile.username}',
                      textAlign: TextAlign.center,
                      style: AppFonts.jakarta(
                        color: theme.textSecondary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: theme.chipFill,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: theme.chipBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              sharedMood.icon,
                              size: 17,
                              color: theme.accent,
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                profile.currentMood == null
                                    ? '${sharedMood.labelRoman} • not shared yet'
                                    : '${sharedMood.labelRoman} • '
                                          '${timeAgo(profile.moodUpdatedAt)}',
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.jakarta(
                                  color: theme.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (statusLine.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        '"$statusLine"',
                        textAlign: TextAlign.center,
                        style: AppFonts.jakarta(
                          color: theme.textSecondary,
                          fontSize: 14,
                          height: 1.35,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    GlassCard(
                      accent: theme.accent,
                      theme: theme,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 6,
                      ),
                      child: Column(
                        children: [
                          _profileRow(
                            icon: Icons.person_outline,
                            label: 'Display name',
                            value: (profile.displayName ?? '').trim().isEmpty
                                ? 'Add your name'
                                : profile.displayName!.trim(),
                            onTap: () => _editTextField(
                              title: 'Display name',
                              label: 'Display name',
                              initialValue: profile.displayName ?? '',
                              hint: 'e.g. Tahseen',
                              onSave: (String value) =>
                                  _save(displayName: value),
                            ),
                          ),
                          _divider(),
                          _profileRow(
                            icon: Icons.alternate_email,
                            label: 'Username',
                            value: profile.username == null
                                ? 'Set a username'
                                : '@${profile.username}',
                            onTap: () => _editTextField(
                              title: 'Username',
                              label: 'Username',
                              initialValue: profile.username ?? '',
                              hint: 'e.g. tahseen_alam',
                              prefix: '@',
                              requireValue: true,
                              helper:
                                  '3-20 characters: small letters, '
                                  'numbers and underscore. Friends '
                                  'find you with this.',
                              onSave: (String value) => _save(username: value),
                            ),
                          ),
                          _divider(),
                          _profileRow(
                            icon: Icons.short_text,
                            label: 'Status line',
                            value: statusLine.isEmpty
                                ? 'Add a status line'
                                : statusLine,
                            onTap: () => _editTextField(
                              title: 'Status line',
                              label: 'Status line',
                              initialValue: profile.moodNote ?? '',
                              hint: 'e.g. nothing just chill',
                              maxLength: 80,
                              onSave: (String value) => _save(moodNote: value),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    GlassCard(
                      accent: theme.accent,
                      theme: theme,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 6,
                      ),
                      child: Column(
                        children: [
                          _profileRow(
                            icon: Icons.visibility_outlined,
                            label: 'Who can see my mood?',
                            value: _visibilityLabel,
                            onTap: _editVisibility,
                            trailing: Icon(
                              Icons.chevron_right,
                              color: theme.textFaint,
                            ),
                          ),
                          _divider(),
                          _profileRow(
                            icon: Icons.notifications_outlined,
                            label: 'Friend mood notifications',
                            value: 'Notify me when a friend\'s mood changes',
                            trailing: Switch(
                              value: profile.notifyMoodChanges,
                              activeThumbColor: theme.accent,
                              onChanged: _savingToggle
                                  ? null
                                  : (bool value) =>
                                        unawaited(_toggleNotify(value)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Tap your picture to change it. Friends see '
                      'your picture, name and mood status.',
                      textAlign: TextAlign.center,
                      style: AppFonts.jakarta(
                        color: theme.textFaint,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
