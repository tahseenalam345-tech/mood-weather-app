// ignore_for_file: experimental_member_use — StreamAudioSource is
// experimental in just_audio 0.9.46; it is the only way to serve a
// cached prefix and stream the rest (see class doc).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

/// One streamed track to pre-warm: stable [id] (the track's asset
/// path, unique across Tilawat + Calm Music), its [url], and its
/// known [durationSeconds] so the prefix can be sized to roughly
/// the first 14 seconds whatever the bitrate is.
class AudioPrefixTrack {
  const AudioPrefixTrack({
    required this.id,
    required this.url,
    required this.durationSeconds,
  });

  final String id;
  final String url;
  final int durationSeconds;
}

class _PrefixMetadata {
  const _PrefixMetadata({
    required this.url,
    required this.totalLength,
    required this.prefixLength,
    required this.contentType,
  });

  final String url;
  final int totalLength;
  final int prefixLength;
  final String contentType;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': 1,
    'url': url,
    'totalLength': totalLength,
    'prefixLength': prefixLength,
    'contentType': contentType,
  };

  static _PrefixMetadata? fromJson(Map<String, dynamic> json) {
    try {
      final String url = json['url'] as String;
      final int total = (json['totalLength'] as num).toInt();
      final int prefix = (json['prefixLength'] as num).toInt();
      final String type = json['contentType'] as String;
      if (url.isEmpty || total <= 0 || prefix <= 0 || prefix > total) {
        return null;
      }
      return _PrefixMetadata(
        url: url,
        totalLength: total,
        prefixLength: prefix,
        contentType: type.isEmpty ? 'audio/mpeg' : type,
      );
    } catch (_) {
      return null;
    }
  }
}

/// First-seconds prefix cache for streamed Tilawat + Calm Music
/// (v1.15.0).
///
/// Why not just_audio's LockCachingAudioSource? In just_audio
/// 0.9.46 it downloads the WHOLE file once a request starts, and
/// treats an existing cache file as the complete track — so it
/// cannot pre-warm only the first 10–15 seconds without pulling
/// entire 17-minute recitations in the background, and a partial
/// file at the cache path would look like a truncated track.
///
/// This service instead range-downloads only a prefix (sized to
/// ~14 seconds from the file's total length + known duration,
/// clamped 48–512 KiB) into the OS cache directory, one track
/// at a time. Playback uses a [StreamAudioSource] that serves
/// the cached prefix first, then continues with HTTP range
/// streaming from exactly where the prefix ends — seeks beyond
/// the prefix use range requests too. Any cache problem returns
/// null / throws into the caller's plain-streaming fallback, so
/// playback is never broken by the cache.
///
/// Android note: StreamAudioSource runs through just_audio's
/// localhost HTTP proxy, which needs cleartext-to-127.0.0.1 —
/// see android/app/src/main/res/xml/network_security_config.xml
/// (loopback only, never general cleartext).
class AudioPrefixCacheService {
  AudioPrefixCacheService._();

  static final AudioPrefixCacheService instance = AudioPrefixCacheService._();

  /// Prefix sizing: ~14 seconds, clamped so very low/high
  /// bitrates still land near the requested 10–15 seconds.
  // v1.15.1 — floor lowered 192→48 KiB: at low bitrates the
  // 192 KiB floor stretched the prefix well past ~15 s (e.g.
  // ~49 s at 32 kbps); 48 KiB keeps the ~14 s sizing honest
  // down to ~27 kbps and is still plenty to start decoding.
  static const int _minPrefixBytes = 48 * 1024;
  static const int _maxPrefixBytes = 512 * 1024;
  static const int _fallbackPrefixBytes = 128 * 1024;
  static const int _targetSeconds = 14;

  Directory? _dir;
  Future<Directory>? _dirFuture;

  /// In-flight pre-warm downloads, deduped by track id.
  final Map<String, Future<bool>> _downloads = <String, Future<bool>>{};

  /// Metadata already verified this session, keyed by track id,
  /// so a tap does not wait on file checks it already passed.
  final Map<String, _PrefixMetadata> _verified = <String, _PrefixMetadata>{};

  String _fileStem(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<Directory> _cacheDir() {
    final Directory? dir = _dir;
    if (dir != null) return Future<Directory>.value(dir);
    return _dirFuture ??= () async {
      final Directory temp = await getTemporaryDirectory();
      final Directory cache = Directory('${temp.path}/audio_prefix_cache');
      if (!await cache.exists()) await cache.create(recursive: true);
      _dir = cache;
      return cache;
    }();
  }

  Future<File> _prefixFile(String id) async {
    final Directory dir = await _cacheDir();
    return File('${dir.path}/${_fileStem(id)}.prefix');
  }

  Future<File> _metadataFile(String id) async {
    final Directory dir = await _cacheDir();
    return File('${dir.path}/${_fileStem(id)}.json');
  }

  /// Reads + verifies cached metadata for [id]/[url]: the JSON
  /// must parse, the URL must still match, and the prefix file
  /// must exist at exactly the recorded length. Anything else is
  /// treated as "not cached" (and re-warmed quietly).
  Future<_PrefixMetadata?> _readMetadata(String id, String url) async {
    if (kIsWeb) return null;
    final _PrefixMetadata? verified = _verified[id];
    if (verified != null && verified.url == url) return verified;
    try {
      final File metaFile = await _metadataFile(id);
      if (!await metaFile.exists()) return null;
      final _PrefixMetadata? metadata = _PrefixMetadata.fromJson(
        jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>,
      );
      if (metadata == null || metadata.url != url) return null;
      final File prefix = await _prefixFile(id);
      if (!await prefix.exists() ||
          await prefix.length() != metadata.prefixLength) {
        return null;
      }
      _verified[id] = metadata;
      return metadata;
    } catch (_) {
      return null;
    }
  }

  /// True when a verified prefix is already on disk.
  Future<bool> isReady(AudioPrefixTrack track) async =>
      await _readMetadata(track.id, track.url) != null;

  /// Playback source serving the cached prefix then streaming
  /// the rest, or null when no verified prefix exists (caller
  /// falls back to plain streaming). Never throws.
  Future<AudioSource?> sourceFor({
    required String id,
    required String url,
  }) async {
    try {
      final _PrefixMetadata? metadata = await _readMetadata(id, url);
      if (metadata == null) return null;
      final File prefix = await _prefixFile(id);
      return _PrefixAudioSource(
        prefixFile: prefix,
        url: url,
        metadata: metadata,
      );
    } catch (_) {
      return null;
    }
  }

  /// Downloads the prefix for one track. Sequential use only —
  /// the coordinator warms one track at a time. [shouldContinue]
  /// is checked before starting and between chunks; returning
  /// false aborts cleanly (partial file deleted) so pre-warm
  /// never competes with something the user is playing.
  /// Returns true when a verified prefix is on disk afterwards.
  Future<bool> prewarmOne(
    AudioPrefixTrack track, {
    required bool Function() shouldContinue,
  }) {
    if (kIsWeb) return Future<bool>.value(false);
    final Future<bool>? existing = _downloads[track.id];
    if (existing != null) return existing;
    late final Future<bool> download;
    download = _download(track, shouldContinue: shouldContinue).whenComplete(
      () {
        if (identical(_downloads[track.id], download)) {
          _downloads.remove(track.id);
        }
      },
    );
    _downloads[track.id] = download;
    return download;
  }

  Future<bool> _download(
    AudioPrefixTrack track, {
    required bool Function() shouldContinue,
  }) async {
    if (await isReady(track)) return true;
    if (!shouldContinue()) return false;

    final http.Client client = http.Client();
    File? tempFile;
    IOSink? sink;
    try {
      // Ask for exactly the target bytes (v1.15.1), not a fixed
      // 512 KiB: a HEAD first sizes the prefix from the real
      // total length + known duration, then the Range GET asks
      // for precisely that many bytes. HEAD failure falls back
      // to the old max-range ask, trimmed while reading.
      int? headTargetBytes;
      try {
        final http.Response head = await client
            .head(Uri.parse(track.url))
            .timeout(const Duration(seconds: 10));
        final int? headTotal = head.contentLength;
        if (head.statusCode == 200 && headTotal != null && headTotal > 0) {
          headTargetBytes = _targetPrefixBytes(
            totalLength: headTotal,
            durationSeconds: track.durationSeconds,
          );
        }
      } catch (_) {
        headTargetBytes = null;
      }
      if (!shouldContinue()) return false;
      final int askBytes = headTargetBytes ?? _maxPrefixBytes;
      final http.Request request = http.Request('GET', Uri.parse(track.url))
        ..headers['Range'] = 'bytes=0-${askBytes - 1}'
        ..headers['Accept-Encoding'] = 'identity';
      final http.StreamedResponse response = await client
          .send(request)
          .timeout(const Duration(seconds: 15));

      final int? totalLength = _totalLengthOf(response);
      if (response.statusCode != 206 && response.statusCode != 200) {
        await response.stream.drain<void>().catchError((_) {});
        return false;
      }
      if (totalLength == null || totalLength <= 0) {
        // Without a total length the player cannot be told the
        // real duration/size, so this prefix would not be usable.
        await response.stream.drain<void>().catchError((_) {});
        return false;
      }
      if (response.statusCode == 206) {
        final int? rangeStart = _rangeStartOf(response);
        if (rangeStart != 0) {
          await response.stream.drain<void>().catchError((_) {});
          return false;
        }
      }

      // The HEAD-sized target is what was actually asked for;
      // recomputing from the GET total could demand more bytes
      // than the Range request requested (short-read failure).
      final int targetBytes =
          headTargetBytes ??
          _targetPrefixBytes(
            totalLength: totalLength,
            durationSeconds: track.durationSeconds,
          );
      final String contentType =
          response.headers['content-type']?.split(';').first.trim() ??
          'audio/mpeg';

      final File prefixFile = await _prefixFile(track.id);
      tempFile = File('${prefixFile.path}.part');
      if (await tempFile.exists()) await tempFile.delete();
      sink = tempFile.openWrite();

      int written = 0;
      await for (final List<int> chunk in response.stream.timeout(
        const Duration(seconds: 20),
      )) {
        if (!shouldContinue()) {
          throw const _PrewarmAborted();
        }
        if (written >= targetBytes) break;
        final int take = math.min(chunk.length, targetBytes - written);
        sink.add(take == chunk.length ? chunk : chunk.sublist(0, take));
        written += take;
        if (written >= targetBytes) break;
      }
      await sink.flush();
      await sink.close();
      sink = null;

      final int expected = math.min(targetBytes, totalLength);
      if (written != expected) {
        // Short read (connection dropped): do not cache a prefix
        // whose length disagrees with its metadata.
        await tempFile.delete().catchError((_) => tempFile!);
        return false;
      }

      if (await prefixFile.exists()) await prefixFile.delete();
      await tempFile.rename(prefixFile.path);
      tempFile = null;

      final _PrefixMetadata metadata = _PrefixMetadata(
        url: track.url,
        totalLength: totalLength,
        prefixLength: written,
        contentType: contentType.isEmpty ? 'audio/mpeg' : contentType,
      );
      final File metaFile = await _metadataFile(track.id);
      final File metaTemp = File('${metaFile.path}.part');
      await metaTemp.writeAsString(jsonEncode(metadata.toJson()), flush: true);
      if (await metaFile.exists()) await metaFile.delete();
      await metaTemp.rename(metaFile.path);
      _verified[track.id] = metadata;
      return true;
    } on _PrewarmAborted {
      return false;
    } catch (e) {
      debugPrint('Audio prefix pre-warm failed for ${track.id}: $e');
      return false;
    } finally {
      try {
        await sink?.close();
      } catch (_) {
        // Best-effort cleanup.
      }
      client.close();
      final File? leftover = tempFile;
      if (leftover != null) {
        try {
          if (await leftover.exists()) await leftover.delete();
        } catch (_) {
          // A stale .part file is overwritten next attempt.
        }
      }
    }
  }

  int _targetPrefixBytes({
    required int totalLength,
    required int durationSeconds,
  }) {
    if (durationSeconds <= 0) {
      return math.min(_fallbackPrefixBytes, totalLength);
    }
    final int byDuration = (totalLength * _targetSeconds / durationSeconds)
        .round();
    return byDuration
        .clamp(_minPrefixBytes, _maxPrefixBytes)
        .clamp(0, totalLength);
  }

  int? _totalLengthOf(http.StreamedResponse response) {
    final String? contentRange = response.headers['content-range'];
    if (contentRange != null) {
      final RegExpMatch? match = RegExp(r'bytes\s+\d+-\d+/(\d+)')
          .firstMatch(contentRange);
      if (match != null) return int.tryParse(match.group(1)!);
    }
    if (response.statusCode == 200) return response.contentLength;
    return null;
  }

  int? _rangeStartOf(http.StreamedResponse response) {
    final String? contentRange = response.headers['content-range'];
    if (contentRange == null) return null;
    final RegExpMatch? match = RegExp(r'bytes\s+(\d+)-')
        .firstMatch(contentRange);
    return match == null ? null : int.tryParse(match.group(1)!);
  }
}

class _PrewarmAborted implements Exception {
  const _PrewarmAborted();
}

/// Serves [metadata.prefixLength] bytes from disk, then continues
/// with HTTP range streaming — one seamless byte stream to the
/// player, with the real total length and content type.
class _PrefixAudioSource extends StreamAudioSource {
  _PrefixAudioSource({
    required this.prefixFile,
    required this.url,
    required this.metadata,
  });

  final File prefixFile;
  final String url;
  final _PrefixMetadata metadata;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final int total = metadata.totalLength;
    final int from = (start ?? 0).clamp(0, total);
    final int to = (end ?? total).clamp(from, total);
    return StreamAudioResponse(
      rangeRequestsSupported: true,
      sourceLength: total,
      contentLength: to - from,
      offset: from,
      contentType: metadata.contentType,
      stream: _serve(from, to),
    );
  }

  Stream<List<int>> _serve(int from, int to) async* {
    int cursor = from;
    if (cursor < metadata.prefixLength && cursor < to) {
      final int prefixEnd = math.min(metadata.prefixLength, to);
      await for (final List<int> chunk in prefixFile.openRead(
        cursor,
        prefixEnd,
      )) {
        cursor += chunk.length;
        yield chunk;
      }
    }
    if (cursor >= to) return;

    final http.Client client = http.Client();
    try {
      final http.Request request = http.Request('GET', Uri.parse(url))
        ..headers['Range'] = 'bytes=$cursor-${to - 1}'
        ..headers['Accept-Encoding'] = 'identity';
      final http.StreamedResponse response = await client
          .send(request)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 416 && cursor >= metadata.totalLength) {
        return;
      }
      if (response.statusCode != 206 && response.statusCode != 200) {
        throw HttpException(
          'Range request failed (${response.statusCode})',
          uri: Uri.parse(url),
        );
      }
      // A 200 means the server ignored Range: skip forward to the
      // cursor so the byte stream stays continuous either way.
      int skip = response.statusCode == 200 ? cursor : 0;
      await for (final List<int> chunk in response.stream) {
        List<int> data = chunk;
        if (skip > 0) {
          if (skip >= data.length) {
            skip -= data.length;
            continue;
          }
          data = data.sublist(skip);
          skip = 0;
        }
        final int remaining = to - cursor;
        if (remaining <= 0) break;
        if (data.length > remaining) data = data.sublist(0, remaining);
        cursor += data.length;
        yield data;
        if (cursor >= to) break;
      }
    } finally {
      client.close();
    }
  }
}
