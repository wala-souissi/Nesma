import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'harvest_session.dart';

/// The farmer's finished sessions as saved on the phone.
class StoredSessions {
  const StoredSessions({this.pending = const [], this.published = const []});

  /// Finished but not published yet (no network, error...).
  final List<FinishedSession> pending;

  /// IDs of sessions already published (to ignore a repeated FINISH and to
  /// acknowledge SD replays). Only the most recent ones are kept.
  final List<String> published;

  static const maxPublishedIds = 300;

  Map<String, Object> toJson() => {
    'pending': [for (final s in pending) s.toJson()],
    'published': published,
  };

  static StoredSessions fromJson(Map<String, dynamic> j) => StoredSessions(
    pending: [
      for (final s in (j['pending'] as List? ?? const []))
        FinishedSession.fromJson(s as Map<String, dynamic>),
    ],
    published: [
      for (final id in (j['published'] as List? ?? const [])) id as String,
    ],
  );
}

/// Keeps finished sessions on the phone until they reach the server, so
/// closing the app or losing the network never loses a harvest.
abstract interface class PendingSessionStore {
  Future<StoredSessions> load(String farmerId);
  Future<void> save(String farmerId, StoredSessions sessions);
}

/// Saved in the app's private storage (survives app restarts).
class SharedPrefsSessionStore implements PendingSessionStore {
  static String _key(String farmerId) => 'nesma.sessions.$farmerId';

  @override
  Future<StoredSessions> load(String farmerId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(farmerId));
    if (raw == null) return const StoredSessions();
    try {
      return StoredSessions.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const StoredSessions();
    }
  }

  @override
  Future<void> save(String farmerId, StoredSessions sessions) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key(farmerId), jsonEncode(sessions.toJson()));
  }
}

/// In memory only (demo mode and tests).
class MemorySessionStore implements PendingSessionStore {
  final _data = <String, StoredSessions>{};

  @override
  Future<StoredSessions> load(String farmerId) async =>
      _data[farmerId] ?? const StoredSessions();

  @override
  Future<void> save(String farmerId, StoredSessions sessions) async {
    _data[farmerId] = sessions;
  }
}
