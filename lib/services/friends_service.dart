import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/mood.dart';
import 'auth_service.dart';
import 'supabase_service.dart';

/// Friends + online mood status (v1.20.0).
///
/// Talks to the tables/functions from
/// `supabase/migrations/002_friends_mood_status.sql` on the
/// existing Supabase project (same login as the cloud mood log).
/// Guest mode is untouched: every method here is a no-op or a
/// friendly [FriendsException] when signed out, and when the 002
/// SQL has not been run yet the error is [FriendsSetupNeeded] so
/// the UI can say exactly that instead of crashing.
///
/// Push notifications while the app is fully closed need Firebase
/// (a later step — the `device_tokens` table is ready). While the
/// app is open, Realtime delivers notifications, friendship
/// changes and friends' mood changes live.

/// A user profile as friends/search see it. Mood fields are null
/// when the owner's visibility hides them from this viewer (the
/// database masks them — see search_profiles/get_my_friendships).
class FriendProfile {
  const FriendProfile({
    required this.id,
    this.username,
    this.displayName,
    this.avatarUrl,
    this.currentMood,
    this.moodNote,
    this.moodUpdatedAt,
    this.lastSeenAt,
    this.moodVisibility = 'friends',
    this.notifyMoodChanges = true,
  });

  factory FriendProfile.fromMap(Map<String, dynamic> map) {
    return FriendProfile(
      id: map['id'] as String,
      username: map['username'] as String?,
      displayName: map['display_name'] as String?,
      avatarUrl: map['avatar_url'] as String?,
      currentMood: moodFromId(map['current_mood'] as String?),
      moodNote: map['mood_note'] as String?,
      moodUpdatedAt: _parseTime(map['mood_updated_at']),
      lastSeenAt: _parseTime(map['last_seen_at']),
      moodVisibility: map['mood_visibility'] as String? ?? 'friends',
      notifyMoodChanges: map['notify_mood_changes'] as bool? ?? true,
    );
  }

  final String id;
  final String? username;
  final String? displayName;
  final String? avatarUrl;
  final Mood? currentMood;
  final String? moodNote;
  final DateTime? moodUpdatedAt;
  final DateTime? lastSeenAt;

  /// Only meaningful on the signed-in user's own profile.
  final String moodVisibility;
  final bool notifyMoodChanges;

  String get displayLabel {
    final String? name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final String? user = username?.trim();
    if (user != null && user.isNotEmpty) return user;
    return 'Mood Weather user';
  }

  /// Online = seen in the last 2 minutes (the shell heartbeats
  /// last_seen_at every minute while the app is open).
  bool get isOnline {
    final DateTime? seen = lastSeenAt;
    if (seen == null) return false;
    return DateTime.now().difference(seen).inSeconds < 120;
  }

  static Mood? moodFromId(String? id) {
    if (id == null) return null;
    for (final Mood mood in Mood.values) {
      if (mood.id == id) return mood;
    }
    return null;
  }

  static DateTime? _parseTime(Object? value) {
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }
}

/// One friendship row plus the other person's profile.
class Friendship {
  const Friendship({
    required this.id,
    required this.status,
    required this.requesterId,
    required this.addresseeId,
    required this.other,
    this.blockedBy,
  });

  factory Friendship.fromRpcMap(Map<String, dynamic> map) {
    return Friendship(
      id: map['friendship_id'] as String,
      status: map['status'] as String,
      requesterId: map['requester_id'] as String,
      addresseeId: map['addressee_id'] as String,
      blockedBy: map['blocked_by'] as String?,
      other: FriendProfile(
        id: map['other_id'] as String,
        username: map['other_username'] as String?,
        displayName: map['other_display_name'] as String?,
        avatarUrl: map['other_avatar_url'] as String?,
        currentMood: FriendProfile.moodFromId(
          map['other_current_mood'] as String?,
        ),
        moodNote: map['other_mood_note'] as String?,
        moodUpdatedAt: FriendProfile._parseTime(map['other_mood_updated_at']),
        lastSeenAt: FriendProfile._parseTime(map['other_last_seen_at']),
      ),
    );
  }

  final String id;

  /// 'pending' | 'accepted' | 'blocked'
  final String status;
  final String requesterId;
  final String addresseeId;
  final String? blockedBy;
  final FriendProfile other;

  bool get isAccepted => status == 'accepted';
  bool get isPending => status == 'pending';
  bool get isBlocked => status == 'blocked';

  bool isIncomingFor(String myId) => isPending && addresseeId == myId;
  bool isOutgoingFor(String myId) => isPending && requesterId == myId;
}

/// One in-app notification (friend request / accepted / mood).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.actorId,
    this.actorAvatarUrl,
    this.payload = const <String, dynamic>{},
  });

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    final Object? payload = map['payload'];
    return AppNotification(
      id: map['id'] as String,
      actorId: map['actor_id'] as String?,
      type: map['type'] as String? ?? '',
      title: map['title'] as String? ?? '',
      body: map['body'] as String? ?? '',
      isRead: map['is_read'] as bool? ?? false,
      createdAt: FriendProfile._parseTime(map['created_at']) ?? DateTime.now(),
      payload: payload is Map
          ? Map<String, dynamic>.from(payload)
          : const <String, dynamic>{},
    );
  }

  final String id;
  final String? actorId;

  /// Actor's profile picture, filled in by
  /// [FriendsService.notifications] when visible.
  final String? actorAvatarUrl;

  /// 'friend_request' | 'friend_accepted' | 'mood_changed'
  final String type;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;
  final Map<String, dynamic> payload;
}

/// Friendly failure for the friends UI. [message] is safe to show.
class FriendsException implements Exception {
  const FriendsException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The 002 SQL has not been run in Supabase yet (missing table /
/// column / function). The UI shows setup instructions.
class FriendsSetupNeeded extends FriendsException {
  const FriendsSetupNeeded()
    : super(
        'Friends setup is not finished yet. Run the '
        '002_friends_mood_status.sql file in the Supabase SQL '
        'Editor, then come back here.',
      );
}

/// The avatars storage bucket (003 SQL) has not been created yet.
/// Only profile-picture upload/remove is affected — everything
/// else keeps working.
class AvatarSetupNeeded extends FriendsException {
  const AvatarSetupNeeded()
    : super(
        'Profile pictures need one setup step: run the '
        '003_avatar_storage.sql file in the Supabase SQL Editor, '
        'then try again.',
      );
}

class FriendsService {
  // Named parameter stays public (`authService:`) for call sites.
  // ignore: prefer_initializing_formals
  FriendsService({AuthService? authService}) : _authService = authService;

  final AuthService? _authService;

  String? get _myId => _authService?.currentUser?.id;

  bool get isSignedIn => _myId != null && SupabaseService.isAvailable;

  SupabaseClient get _client => SupabaseService.client;

  /// Unread notification count for the Friends tab badge.
  final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);

  final StreamController<AppNotification> _notificationController =
      StreamController<AppNotification>.broadcast();

  /// Live notifications as they arrive (app open).
  Stream<AppNotification> get liveNotifications =>
      _notificationController.stream;

  final StreamController<void> _friendsChangedController =
      StreamController<void>.broadcast();

  /// Fires when friendships or a friend's mood may have changed —
  /// the Friends screen reloads its lists.
  Stream<void> get friendsChanged => _friendsChangedController.stream;

  RealtimeChannel? _channel;
  String? _channelUserId;

  /// Starts Realtime listening + unread count for the signed-in
  /// user. Safe to call repeatedly and when signed out (no-op).
  Future<void> start() async {
    final String? myId = _myId;
    if (myId == null || !SupabaseService.isAvailable) {
      unreadCount.value = 0;
      return;
    }
    if (_channel != null && _channelUserId == myId) return;
    await stop();
    try {
      _channelUserId = myId;
      _channel = _client
          .channel('friends-$myId')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: myId,
            ),
            callback: (PostgresChangePayload payload) {
              try {
                final AppNotification notification = AppNotification.fromMap(
                  payload.newRecord,
                );
                unreadCount.value = unreadCount.value + 1;
                _notificationController.add(notification);
                _friendsChangedController.add(null);
              } catch (_) {
                // A malformed row never breaks the app.
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'friendships',
            callback: (_) => _friendsChangedController.add(null),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'profiles',
            callback: (_) => _friendsChangedController.add(null),
          )
          .subscribe();
    } catch (_) {
      // Realtime unavailable (or SQL not run yet): lists still
      // load on open / pull-to-refresh.
      _channel = null;
      _channelUserId = null;
    }
    await refreshUnreadCount();
    unawaited(heartbeat());
  }

  Future<void> stop() async {
    final RealtimeChannel? channel = _channel;
    _channel = null;
    _channelUserId = null;
    unreadCount.value = 0;
    if (channel != null) {
      try {
        await _client.removeChannel(channel);
      } catch (_) {
        // Already gone.
      }
    }
  }

  void dispose() {
    unawaited(stop());
    _notificationController.close();
    _friendsChangedController.close();
    unreadCount.dispose();
  }

  String _requireUser() {
    if (!SupabaseService.isAvailable) {
      throw const FriendsException(
        'Online features are unavailable right now. Check your '
        'connection and restart the app.',
      );
    }
    final String? myId = _myId;
    if (myId == null) {
      throw const FriendsException('Sign in to use Friends.');
    }
    return myId;
  }

  /// Maps database errors to friendly ones. Missing table/column/
  /// function means the 002 SQL has not been run yet.
  FriendsException _mapError(Object error) {
    if (error is FriendsException) return error;
    if (error is PostgrestException) {
      final String code = error.code ?? '';
      final String message = error.message.toLowerCase();
      if (code == '42P01' ||
          code == '42703' ||
          code == '42883' ||
          code == 'PGRST202' ||
          code == 'PGRST205' ||
          message.contains('does not exist') ||
          message.contains('could not find')) {
        return const FriendsSetupNeeded();
      }
      if (code == '23505' || message.contains('duplicate key')) {
        return const FriendsException(
          'That username is already taken. Try another one.',
        );
      }
      if (code == '23514' || message.contains('check constraint')) {
        return const FriendsException(
          'Username must be 3-20 characters: small letters, '
          'numbers and underscore only.',
        );
      }
      if (code == '42501' || message.contains('row-level security')) {
        return const FriendsException(
          'That action is not allowed. The other person may have '
          'blocked requests, or the request already changed.',
        );
      }
    }
    if (error is StorageException) {
      final String message = error.message.toLowerCase();
      if (message.contains('bucket not found') ||
          message.contains('bucket does not exist')) {
        return const AvatarSetupNeeded();
      }
      if (message.contains('row-level security') ||
          message.contains('unauthorized') ||
          message.contains('permission')) {
        return const FriendsException(
          'That photo could not be saved. If the 003 SQL was just '
          'run, wait a moment and try again.',
        );
      }
    }
    return const FriendsException(
      'Something went wrong. Check your connection and try again.',
    );
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (error) {
      throw _mapError(error);
    }
  }

  // ---------------------------------------------------------------
  // My profile
  // ---------------------------------------------------------------

  /// The signed-in user's profile row. Creates it if the sign-up
  /// trigger somehow missed it.
  Future<FriendProfile> myProfile() async {
    final String myId = _requireUser();
    return _guard(() async {
      Map<String, dynamic>? row = await _client
          .from('profiles')
          .select()
          .eq('id', myId)
          .maybeSingle();
      if (row == null) {
        final String? name = _authService?.currentUser?.displayName;
        row = await _client
            .from('profiles')
            .insert(<String, dynamic>{'id': myId, 'display_name': name})
            .select()
            .single();
      }
      return FriendProfile.fromMap(row);
    });
  }

  static final RegExp usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');

  /// Saves username / display name / visibility / notify toggle /
  /// status note. Throws [FriendsException] with a friendly
  /// message (e.g. username taken).
  Future<FriendProfile> saveMyProfile({
    required String username,
    required String displayName,
    required String moodVisibility,
    required bool notifyMoodChanges,
    required String moodNote,
  }) async {
    final String myId = _requireUser();
    final String cleanUsername = username.trim().toLowerCase();
    if (cleanUsername.isNotEmpty && !usernamePattern.hasMatch(cleanUsername)) {
      throw const FriendsException(
        'Username must be 3-20 characters: small letters, '
        'numbers and underscore only.',
      );
    }
    return _guard(() async {
      final Map<String, dynamic> row = await _client
          .from('profiles')
          .update(<String, dynamic>{
            'username': cleanUsername.isEmpty ? null : cleanUsername,
            'display_name': displayName.trim().isEmpty
                ? null
                : displayName.trim(),
            'mood_visibility': moodVisibility,
            'notify_mood_changes': notifyMoodChanges,
            'mood_note': moodNote.trim().isEmpty ? null : moodNote.trim(),
            'last_seen_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', myId)
          .select()
          .single();
      return FriendProfile.fromMap(row);
    });
  }

  /// Publishes the current mood as my online status. Fire-and-
  /// forget from Home: failures (signed out, SQL not run, offline)
  /// are silent and never block the mood change.
  Future<void> updateMoodStatus(Mood mood, {String? moodNote}) async {
    final String? myId = _myId;
    if (myId == null || !SupabaseService.isAvailable) return;
    try {
      final DateTime now = DateTime.now().toUtc();
      await _client
          .from('profiles')
          .update(<String, dynamic>{
            'current_mood': mood.id,
            if (moodNote != null)
              'mood_note': moodNote.trim().isEmpty ? null : moodNote.trim(),
            'mood_updated_at': now.toIso8601String(),
            'last_seen_at': now.toIso8601String(),
          })
          .eq('id', myId);
    } catch (_) {
      // Silent: the local app is unaffected.
    }
  }

  /// "I am here" ping for the online dot. Silent on failure.
  Future<void> heartbeat() async {
    final String? myId = _myId;
    if (myId == null || !SupabaseService.isAvailable) return;
    try {
      await _client
          .from('profiles')
          .update(<String, dynamic>{
            'last_seen_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', myId);
    } catch (_) {
      // Silent.
    }
  }

  // ---------------------------------------------------------------
  // Profile picture (Supabase Storage bucket `avatars`, 003 SQL)
  // ---------------------------------------------------------------

  /// Uploads [bytes] as my profile picture to
  /// `avatars/<my-id>/avatar.<ext>` (upsert), then saves the
  /// public URL (cache-busted) on my profile. Throws
  /// [AvatarSetupNeeded] when the bucket does not exist yet.
  Future<FriendProfile> uploadAvatar(
    Uint8List bytes, {
    required String fileExtension,
  }) async {
    final String myId = _requireUser();
    String ext = fileExtension.toLowerCase().replaceAll('.', '');
    if (ext == 'jpeg') ext = 'jpg';
    if (!<String>{'jpg', 'png', 'webp'}.contains(ext)) ext = 'jpg';
    final String contentType = ext == 'png'
        ? 'image/png'
        : ext == 'webp'
        ? 'image/webp'
        : 'image/jpeg';
    return _guard(() async {
      final String path = '$myId/avatar.$ext';
      await _client.storage
          .from('avatars')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(upsert: true, contentType: contentType),
          );
      // Best-effort: drop a previous picture saved under a
      // different extension so only one avatar object remains.
      try {
        final List<FileObject> existing = await _client.storage
            .from('avatars')
            .list(path: myId);
        final List<String> stale = existing
            .map((FileObject f) => '$myId/${f.name}')
            .where((String p) => p != path)
            .toList();
        if (stale.isNotEmpty) {
          await _client.storage.from('avatars').remove(stale);
        }
      } catch (_) {
        // Cleanup failure never blocks the new picture.
      }
      final String publicUrl = _client.storage
          .from('avatars')
          .getPublicUrl(path);
      final String bustedUrl =
          '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
      final Map<String, dynamic> row = await _client
          .from('profiles')
          .update(<String, dynamic>{'avatar_url': bustedUrl})
          .eq('id', myId)
          .select()
          .single();
      return FriendProfile.fromMap(row);
    });
  }

  /// Removes my profile picture: clears avatar_url first (so the
  /// app falls back to the initial avatar immediately), then
  /// deletes the storage object best-effort.
  Future<FriendProfile> removeAvatar() async {
    final String myId = _requireUser();
    return _guard(() async {
      final Map<String, dynamic> row = await _client
          .from('profiles')
          .update(<String, dynamic>{'avatar_url': null})
          .eq('id', myId)
          .select()
          .single();
      try {
        final List<FileObject> existing = await _client.storage
            .from('avatars')
            .list(path: myId);
        if (existing.isNotEmpty) {
          await _client.storage
              .from('avatars')
              .remove(
                existing.map((FileObject f) => '$myId/${f.name}').toList(),
              );
        }
      } catch (_) {
        // Bucket missing / already gone: the profile is cleared,
        // which is what the user sees.
      }
      return FriendProfile.fromMap(row);
    });
  }

  // ---------------------------------------------------------------
  // Search + friendships
  // ---------------------------------------------------------------

  Future<List<FriendProfile>> searchUsers(String query) async {
    _requireUser();
    final String clean = query.trim();
    if (clean.length < 2) return const <FriendProfile>[];
    return _guard(() async {
      final List<dynamic> rows = await _client.rpc(
        'search_profiles',
        params: <String, dynamic>{'search_query': clean},
      );
      return rows
          .map(
            (dynamic row) =>
                FriendProfile.fromMap(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
    });
  }

  Future<List<Friendship>> myFriendships() async {
    _requireUser();
    return _guard(() async {
      final List<dynamic> rows = await _client.rpc('get_my_friendships');
      return rows
          .map(
            (dynamic row) =>
                Friendship.fromRpcMap(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
    });
  }

  Future<void> sendFriendRequest(String otherUserId) async {
    final String myId = _requireUser();
    await _guard(() async {
      await _client.from('friendships').insert(<String, dynamic>{
        'requester_id': myId,
        'addressee_id': otherUserId,
        'status': 'pending',
      });
    });
  }

  Future<void> acceptFriendRequest(String friendshipId) async {
    _requireUser();
    await _guard(() async {
      await _client
          .from('friendships')
          .update(<String, dynamic>{'status': 'accepted'})
          .eq('id', friendshipId);
    });
  }

  /// Cancel a sent request, decline an incoming one, remove a
  /// friend, or unblock (only the blocker can delete a blocked
  /// row — the database enforces it).
  Future<void> deleteFriendship(String friendshipId) async {
    _requireUser();
    await _guard(() async {
      await _client.from('friendships').delete().eq('id', friendshipId);
    });
  }

  Future<void> blockUser(String otherUserId) async {
    _requireUser();
    await _guard(() async {
      await _client.rpc(
        'block_user',
        params: <String, dynamic>{'other_user_id': otherUserId},
      );
    });
  }

  // ---------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------

  Future<List<AppNotification>> notifications() async {
    final String myId = _requireUser();
    return _guard(() async {
      final List<dynamic> rows = await _client
          .from('notifications')
          .select()
          .eq('user_id', myId)
          .order('created_at', ascending: false)
          .limit(100);
      final List<AppNotification> items = rows
          .map(
            (dynamic row) =>
                AppNotification.fromMap(Map<String, dynamic>.from(row as Map)),
          )
          .toList();
      // Best-effort actor pictures: RLS only returns profiles
      // whose mood is visible to me, so hidden users simply keep
      // the icon fallback in the UI.
      try {
        final Set<String> actorIds = items
            .map((AppNotification n) => n.actorId)
            .whereType<String>()
            .toSet();
        if (actorIds.isNotEmpty) {
          final List<dynamic> profiles = await _client
              .from('profiles')
              .select('id, avatar_url')
              .inFilter('id', actorIds.toList());
          final Map<String, String?> avatars = <String, String?>{
            for (final dynamic row in profiles)
              (row as Map)['id'] as String: row['avatar_url'] as String?,
          };
          return items
              .map(
                (AppNotification n) => AppNotification(
                  id: n.id,
                  actorId: n.actorId,
                  actorAvatarUrl: avatars[n.actorId],
                  type: n.type,
                  title: n.title,
                  body: n.body,
                  isRead: n.isRead,
                  createdAt: n.createdAt,
                  payload: n.payload,
                ),
              )
              .toList();
        }
      } catch (_) {
        // Pictures are decoration; the list itself already loaded.
      }
      return items;
    });
  }

  Future<void> refreshUnreadCount() async {
    final String? myId = _myId;
    if (myId == null || !SupabaseService.isAvailable) {
      unreadCount.value = 0;
      return;
    }
    try {
      final List<dynamic> rows = await _client
          .from('notifications')
          .select('id')
          .eq('user_id', myId)
          .eq('is_read', false);
      unreadCount.value = rows.length;
    } catch (_) {
      // SQL not run yet / offline: badge just stays as it is.
    }
  }

  Future<void> markNotificationRead(String notificationId) async {
    _requireUser();
    await _guard(() async {
      await _client
          .from('notifications')
          .update(<String, dynamic>{'is_read': true})
          .eq('id', notificationId);
    });
    await refreshUnreadCount();
  }

  Future<void> markAllNotificationsRead() async {
    final String myId = _requireUser();
    await _guard(() async {
      await _client
          .from('notifications')
          .update(<String, dynamic>{'is_read': true})
          .eq('user_id', myId)
          .eq('is_read', false);
    });
    unreadCount.value = 0;
  }
}

/// "just now" / "5m ago" / "2h ago" / "3d ago" for mood + last
/// seen times.
String timeAgo(DateTime? time) {
  if (time == null) return '';
  final Duration diff = DateTime.now().difference(time);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${time.day}/${time.month}/${time.year}';
}
