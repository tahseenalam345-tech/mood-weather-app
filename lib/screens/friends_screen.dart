import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/mood.dart';
import '../services/auth_service.dart';
import '../services/friends_service.dart';
import '../theme/app_fonts.dart';
import '../theme/mood_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/profile_avatar.dart';
import 'profile_screen.dart';
import 'auth_screen.dart';

/// Friends tab (v1.20.0, profile header v1.21.0): compact
/// WhatsApp-style profile header (tap -> separate Profile page,
/// no always-visible text fields), friend search, requests,
/// friends with their live mood, and notifications.
///
/// Guest mode shows a sign-in prompt (the rest of the app is
/// untouched). When the 002 SQL has not been run in Supabase yet,
/// a friendly setup card explains that instead of an error dump.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.friendsService,
    required this.authService,
    required this.theme,
    required this.currentMood,
    required this.onOpenAuth,
  });

  final FriendsService friendsService;
  final AuthService? authService;
  final MoodTheme theme;

  /// The mood picked on Home — "Share my mood" publishes this.
  final Mood currentMood;

  final ValueChanged<AuthMode> onOpenAuth;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  bool _loading = true;
  String? _error;
  bool _setupNeeded = false;
  FriendProfile? _myProfile;
  List<Friendship> _friendships = const <Friendship>[];

  final TextEditingController _searchController = TextEditingController();

  List<FriendProfile>? _searchResults;
  bool _searching = false;
  final Set<String> _busyIds = <String>{};

  String? _loadedUserId;
  StreamSubscription<void>? _changedSubscription;
  Timer? _reloadDebounce;

  FriendsService get _service => widget.friendsService;
  String? get _myId => widget.authService?.currentUser?.id;
  bool get _signedIn => _service.isSignedIn;

  @override
  void initState() {
    super.initState();
    _changedSubscription = _service.friendsChanged.listen((_) {
      _reloadDebounce?.cancel();
      _reloadDebounce = Timer(const Duration(milliseconds: 600), () {
        if (mounted && _signedIn) _load(silent: true);
      });
    });
    _load();
  }

  @override
  void didUpdateWidget(FriendsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Signed in/out while the tab exists in the IndexedStack.
    // (The AuthService object is the same; compare user ids.)
    if (_loadedUserId != _myId) {
      _loadedUserId = _myId;
      _searchResults = null;
      _load();
    }
  }

  @override
  void dispose() {
    _changedSubscription?.cancel();
    _reloadDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    _loadedUserId = _myId;
    if (!_signedIn) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = null;
          _setupNeeded = false;
        });
      }
      return;
    }
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final FriendProfile profile = await _service.myProfile();
      final List<Friendship> friendships = await _service.myFriendships();
      if (!mounted) return;
      setState(() {
        _myProfile = profile;
        _friendships = friendships;
        _loading = false;
        _error = null;
        _setupNeeded = false;
      });
      unawaited(_service.refreshUnreadCount());
    } on FriendsSetupNeeded {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _setupNeeded = true;
        _error = null;
      });
    } on FriendsException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
        _setupNeeded = false;
      });
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _runAction(
    String busyKey,
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    setState(() => _busyIds.add(busyKey));
    try {
      await action();
      if (successMessage != null) _showMessage(successMessage);
      await _load(silent: true);
    } on FriendsException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busyIds.remove(busyKey));
    }
  }

  Future<void> _search() async {
    final String query = _searchController.text.trim();
    if (query.length < 2) {
      _showMessage('Type at least 2 characters to search.');
      return;
    }
    setState(() => _searching = true);
    try {
      final List<FriendProfile> results = await _service.searchUsers(query);
      if (!mounted) return;
      setState(() => _searchResults = results);
    } on FriendsException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Friendship? _friendshipWith(String otherId) {
    for (final Friendship f in _friendships) {
      if (f.other.id == otherId) return f;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = widget.theme;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Friends',
                    style: AppFonts.jakarta(
                      color: theme.textPrimary,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_signedIn) _notificationsButton(theme),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'See your friends\' mood, and let them see yours.',
              style: AppFonts.jakarta(
                color: theme.textSecondary,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 16),
            if (!_signedIn)
              _signInCard(theme)
            else if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_setupNeeded)
              _setupCard(theme)
            else if (_error != null)
              _errorCard(theme)
            else ...[
              _profileHeaderCard(theme),
              const SizedBox(height: 14),
              _searchCard(theme),
              ..._requestsSections(theme),
              const SizedBox(height: 14),
              _friendsSection(theme),
              ..._blockedSection(theme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _notificationsButton(MoodTheme theme) {
    return ValueListenableBuilder<int>(
      valueListenable: _service.unreadCount,
      builder: (context, unread, _) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              icon: Icon(
                Icons.notifications_outlined,
                color: theme.textPrimary,
              ),
              tooltip: 'Notifications',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NotificationsScreen(
                      friendsService: _service,
                      theme: theme,
                    ),
                  ),
                );
              },
            ),
            if (unread > 0)
              Positioned(
                right: 2,
                top: 2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: theme.accent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: AppFonts.jakarta(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _signInCard(MoodTheme theme) {
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.people_outline, color: theme.accent, size: 32),
          const SizedBox(height: 10),
          Text(
            'Sign in to add friends',
            style: AppFonts.jakarta(
              color: theme.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Friends need an account so your mood status can reach '
            'them. Everything else in the app works without one.',
            style: AppFonts.jakarta(
              color: theme.textSecondary,
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => widget.onOpenAuth(AuthMode.signIn),
            style: FilledButton.styleFrom(backgroundColor: theme.accent),
            child: const Text('Sign in / Create account'),
          ),
        ],
      ),
    );
  }

  Widget _setupCard(MoodTheme theme) {
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.build_circle_outlined, color: theme.accent, size: 32),
          const SizedBox(height: 10),
          Text(
            'One setup step left',
            style: AppFonts.jakarta(
              color: theme.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'The friends database is not set up yet. Run the file '
            'supabase/migrations/002_friends_mood_status.sql in the '
            'Supabase SQL Editor (one time), then pull down to '
            'refresh here. The rest of the app works as normal.',
            style: AppFonts.jakarta(
              color: theme.textSecondary,
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: () => _load(),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _errorCard(MoodTheme theme) {
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _error ?? 'Something went wrong.',
            style: AppFonts.jakarta(
              color: theme.textPrimary,
              fontSize: 14,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _load(),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(
    MoodTheme theme,
    String label, {
    String? hint,
    String? prefix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
      labelStyle: AppFonts.jakarta(color: theme.textSecondary),
      hintStyle: AppFonts.jakarta(color: theme.textFaint),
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
    );
  }

  /// Compact profile header (v1.21.0): picture, name, username,
  /// mood + status line — read-only. Tapping opens the separate
  /// Profile page where details are edited row by row.
  Widget _profileHeaderCard(MoodTheme theme) {
    final FriendProfile? profile = _myProfile;
    if (profile == null) return const SizedBox.shrink();
    final Mood sharedMood = profile.currentMood ?? widget.currentMood;
    final String statusLine = (profile.moodNote ?? '').trim();
    final String visibilityLabel = switch (profile.moodVisibility) {
      'everyone' => 'Visible to everyone',
      'nobody' => 'Mood private',
      _ => 'Visible to friends',
    };
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      padding: const EdgeInsets.all(16),
      child: InkWell(
        onTap: _openProfile,
        borderRadius: BorderRadius.circular(18),
        child: Row(
          children: [
            ProfileAvatar(
              profile: profile,
              size: 62,
              fallbackMood: widget.currentMood,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.displayLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jakarta(
                      color: theme.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    profile.username == null
                        ? 'Set a username so friends can find you'
                        : '@${profile.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jakarta(
                      color: theme.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(sharedMood.icon, size: 15, color: theme.accent),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          profile.currentMood == null
                              ? '${sharedMood.labelRoman} • not shared yet'
                              : '${sharedMood.labelRoman} • '
                                    '${timeAgo(profile.moodUpdatedAt)}'
                                    '${statusLine.isEmpty ? '' : ' — $statusLine'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jakarta(
                            color: theme.textPrimary,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    visibilityLabel,
                    style: AppFonts.jakarta(
                      color: theme.textFaint,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.edit_outlined, color: theme.accent, size: 20),
                const SizedBox(height: 3),
                Text(
                  'Edit profile',
                  style: AppFonts.jakarta(
                    color: theme.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openProfile() async {
    final FriendProfile? profile = _myProfile;
    if (profile == null) return;
    await Navigator.of(context).push<FriendProfile>(
      MaterialPageRoute<FriendProfile>(
        builder: (_) => ProfileScreen(
          friendsService: _service,
          theme: widget.theme,
          currentMood: widget.currentMood,
          initialProfile: profile,
        ),
      ),
    );
    // Whatever was edited there, show it fresh here.
    if (mounted) await _load(silent: true);
  }

  Widget _searchCard(MoodTheme theme) {
    final List<FriendProfile>? results = _searchResults;
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Find friends',
            style: AppFonts.jakarta(
              color: theme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  autocorrect: false,
                  onSubmitted: (_) => _search(),
                  style: AppFonts.jakarta(color: theme.textPrimary),
                  decoration: _fieldDecoration(
                    theme,
                    'Search by username',
                    hint: 'e.g. ali',
                    prefix: '@',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _searching ? null : _search,
                style: FilledButton.styleFrom(backgroundColor: theme.accent),
                child: Text(_searching ? '…' : 'Search'),
              ),
            ],
          ),
          if (results != null) ...[
            const SizedBox(height: 8),
            if (results.isEmpty)
              Text(
                'No one found with that username. Ask your friend '
                'to set a username in their Friends tab first.',
                style: AppFonts.jakarta(
                  color: theme.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              )
            else
              for (final FriendProfile person in results)
                _personRow(theme, person, trailing: _searchTrailing(person)),
          ],
        ],
      ),
    );
  }

  Widget _searchTrailing(FriendProfile person) {
    final Friendship? existing = _friendshipWith(person.id);
    final String myId = _myId ?? '';
    if (existing == null) {
      return FilledButton(
        onPressed: _busyIds.contains(person.id)
            ? null
            : () => _runAction(
                person.id,
                () => _service.sendFriendRequest(person.id),
                successMessage: 'Friend request sent.',
              ),
        child: const Text('Add'),
      );
    }
    if (existing.isAccepted) {
      return const Chip(label: Text('Friends'));
    }
    if (existing.isOutgoingFor(myId)) {
      return OutlinedButton(
        onPressed: _busyIds.contains(existing.id)
            ? null
            : () => _runAction(
                existing.id,
                () => _service.deleteFriendship(existing.id),
                successMessage: 'Request cancelled.',
              ),
        child: const Text('Cancel'),
      );
    }
    if (existing.isIncomingFor(myId)) {
      return FilledButton(
        onPressed: _busyIds.contains(existing.id)
            ? null
            : () => _runAction(
                existing.id,
                () => _service.acceptFriendRequest(existing.id),
                successMessage: 'Friend added.',
              ),
        child: const Text('Accept'),
      );
    }
    return const SizedBox.shrink();
  }

  List<Widget> _requestsSections(MoodTheme theme) {
    final String myId = _myId ?? '';
    final List<Friendship> incoming = _friendships
        .where((Friendship f) => f.isIncomingFor(myId))
        .toList();
    final List<Friendship> outgoing = _friendships
        .where((Friendship f) => f.isOutgoingFor(myId))
        .toList();
    if (incoming.isEmpty && outgoing.isEmpty) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: 14),
      GlassCard(
        accent: theme.accent,
        theme: theme,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (incoming.isNotEmpty) ...[
              Text(
                'Friend requests',
                style: AppFonts.jakarta(
                  color: theme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              for (final Friendship f in incoming)
                _personRow(
                  theme,
                  f.other,
                  trailing: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FilledButton(
                        onPressed: _busyIds.contains(f.id)
                            ? null
                            : () => _runAction(
                                f.id,
                                () => _service.acceptFriendRequest(f.id),
                                successMessage: 'Friend added.',
                              ),
                        child: const Text('Accept'),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton(
                        onPressed: _busyIds.contains(f.id)
                            ? null
                            : () => _runAction(
                                f.id,
                                () => _service.deleteFriendship(f.id),
                              ),
                        child: const Text('Decline'),
                      ),
                    ],
                  ),
                ),
            ],
            if (outgoing.isNotEmpty) ...[
              if (incoming.isNotEmpty) const SizedBox(height: 10),
              Text(
                'Sent requests',
                style: AppFonts.jakarta(
                  color: theme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              for (final Friendship f in outgoing)
                _personRow(
                  theme,
                  f.other,
                  trailing: OutlinedButton(
                    onPressed: _busyIds.contains(f.id)
                        ? null
                        : () => _runAction(
                            f.id,
                            () => _service.deleteFriendship(f.id),
                            successMessage: 'Request cancelled.',
                          ),
                    child: const Text('Cancel'),
                  ),
                ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _friendsSection(MoodTheme theme) {
    final List<Friendship> friends = _friendships
        .where((Friendship f) => f.isAccepted)
        .toList();
    return GlassCard(
      accent: theme.accent,
      theme: theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'My friends (${friends.length})',
            style: AppFonts.jakarta(
              color: theme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          if (friends.isEmpty)
            Text(
              'No friends yet. Search a username above and send '
              'a request — when they accept, their mood will show '
              'here live.',
              style: AppFonts.jakarta(
                color: theme.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            )
          else
            for (final Friendship f in friends) _friendRow(theme, f),
        ],
      ),
    );
  }

  List<Widget> _blockedSection(MoodTheme theme) {
    final String myId = _myId ?? '';
    final List<Friendship> blocked = _friendships
        .where((Friendship f) => f.isBlocked && f.blockedBy == myId)
        .toList();
    if (blocked.isEmpty) return const <Widget>[];
    return <Widget>[
      const SizedBox(height: 14),
      GlassCard(
        accent: theme.accent,
        theme: theme,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Blocked',
              style: AppFonts.jakarta(
                color: theme.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            for (final Friendship f in blocked)
              _personRow(
                theme,
                f.other,
                trailing: OutlinedButton(
                  onPressed: _busyIds.contains(f.id)
                      ? null
                      : () => _runAction(
                          f.id,
                          () => _service.deleteFriendship(f.id),
                          successMessage: 'Unblocked.',
                        ),
                  child: const Text('Unblock'),
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _personRow(
    MoodTheme theme,
    FriendProfile person, {
    required Widget trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          ProfileAvatar(profile: person, size: 44),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: theme.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (person.username != null)
                  Text(
                    '@${person.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.jakarta(
                      color: theme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }

  Widget _friendRow(MoodTheme theme, Friendship friendship) {
    final FriendProfile friend = friendship.other;
    final Mood? mood = friend.currentMood;
    final String moodLine = mood == null
        ? 'Mood hidden or not shared yet'
        : '${mood.labelRoman} (${mood.labelEnglish})'
              '${friend.moodNote != null && friend.moodNote!.isNotEmpty ? ' — ${friend.moodNote}' : ''}';
    final String seenLine = friend.isOnline
        ? 'Online now'
        : friend.lastSeenAt != null
        ? 'Last seen ${timeAgo(friend.lastSeenAt)}'
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProfileAvatar(profile: friend, size: 48, showOnlineDot: true),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  friend.displayLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jakarta(
                    color: theme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (friend.username != null)
                  Text(
                    '@${friend.username}',
                    style: AppFonts.jakarta(
                      color: theme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  moodLine,
                  style: AppFonts.jakarta(
                    color: theme.textPrimary,
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
                Text(
                  <String>[
                    if (friend.moodUpdatedAt != null)
                      'Mood ${timeAgo(friend.moodUpdatedAt)}',
                    if (seenLine.isNotEmpty) seenLine,
                  ].join(' • '),
                  style: AppFonts.jakarta(
                    color: theme.textFaint,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: theme.textSecondary),
            onSelected: (String value) {
              if (value == 'remove') {
                _runAction(
                  friendship.id,
                  () => _service.deleteFriendship(friendship.id),
                  successMessage: 'Friend removed.',
                );
              } else if (value == 'block') {
                _runAction(
                  friendship.id,
                  () => _service.blockUser(friend.id),
                  successMessage: 'User blocked.',
                );
              }
            },
            itemBuilder: (context) => const <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'remove',
                child: Text('Remove friend'),
              ),
              PopupMenuItem<String>(value: 'block', child: Text('Block')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Notifications list (v1.20.0): friend requests, acceptances and
/// friends' mood changes, newest first, with mark-all-read.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.friendsService,
    required this.theme,
  });

  final FriendsService friendsService;
  final MoodTheme theme;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _loading = true;
  String? _error;
  List<AppNotification> _items = const <AppNotification>[];
  StreamSubscription<AppNotification>? _liveSubscription;

  @override
  void initState() {
    super.initState();
    _liveSubscription = widget.friendsService.liveNotifications.listen((_) {
      if (mounted) _load(silent: true);
    });
    _load();
  }

  @override
  void dispose() {
    _liveSubscription?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final List<AppNotification> items = await widget.friendsService
          .notifications();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
        _error = null;
      });
    } on FriendsException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'friend_request':
        return Icons.person_add_outlined;
      case 'friend_accepted':
        return Icons.people_outline;
      case 'mood_changed':
        return Icons.cloud_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final MoodTheme theme = widget.theme;
    final bool hasUnread = _items.any((AppNotification n) => !n.isRead);
    return Scaffold(
      backgroundColor: const Color(0xFF11131F),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Notifications',
          style: AppFonts.jakarta(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          if (hasUnread)
            TextButton(
              onPressed: () async {
                try {
                  await widget.friendsService.markAllNotificationsRead();
                  await _load(silent: true);
                } on FriendsException catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(e.message)));
                  }
                }
              },
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(color: Colors.white70, height: 1.4),
                ),
              ),
            )
          : _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No notifications yet.\nFriend requests and mood '
                  'changes will show here.',
                  textAlign: TextAlign.center,
                  style: AppFonts.jakarta(color: Colors.white70, height: 1.5),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: () => _load(),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final AppNotification item = _items[index];
                  final Mood? mood = FriendProfile.moodFromId(
                    item.payload['mood'] as String?,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      accent: theme.accent,
                      theme: MoodTheme.byMood[Mood.thakaHua],
                      padding: const EdgeInsets.all(14),
                      child: InkWell(
                        onTap: item.isRead
                            ? null
                            : () async {
                                try {
                                  await widget.friendsService
                                      .markNotificationRead(item.id);
                                  await _load(silent: true);
                                } on FriendsException {
                                  // Stay as-is; pull to refresh retries.
                                }
                              },
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.actorAvatarUrl != null &&
                                item.actorAvatarUrl!.isNotEmpty)
                              ProfileAvatar(
                                profile: FriendProfile(
                                  id: item.actorId ?? item.id,
                                  avatarUrl: item.actorAvatarUrl,
                                  displayName: item.title,
                                  currentMood: mood,
                                ),
                                size: 40,
                              )
                            else
                              CircleAvatar(
                                radius: 20,
                                backgroundColor:
                                    (mood == null
                                            ? theme.accent
                                            : MoodTheme.byMood[mood]!.orbBase)
                                        .withValues(alpha: 0.85),
                                child: Icon(
                                  mood?.icon ?? _iconFor(item.type),
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: AppFonts.jakarta(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: item.isRead
                                          ? FontWeight.w600
                                          : FontWeight.w800,
                                    ),
                                  ),
                                  if (item.body.isNotEmpty)
                                    Text(
                                      item.body,
                                      style: AppFonts.jakarta(
                                        color: Colors.white70,
                                        fontSize: 12.5,
                                        height: 1.35,
                                      ),
                                    ),
                                  Text(
                                    timeAgo(item.createdAt),
                                    style: AppFonts.jakarta(
                                      color: Colors.white54,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!item.isRead)
                              Container(
                                width: 9,
                                height: 9,
                                margin: const EdgeInsets.only(top: 5),
                                decoration: BoxDecoration(
                                  color: theme.accent,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
