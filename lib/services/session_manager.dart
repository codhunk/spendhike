import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SessionManager {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _accessTokenKey = 'spendhike_access_token';
  static const String _refreshTokenKey = 'spendhike_refresh_token';
  static const String _userDataKey = 'spendhike_user_data';

  static String? _token;
  static String? _refreshToken;
  static Map<String, dynamic>? _userData;

  static String? get token => _token;
  static String? get refreshToken => _refreshToken;
  static Map<String, dynamic>? get userData => _userData;
  static bool get isLoggedIn =>
      (_token != null && _token!.isNotEmpty) ||
      (_refreshToken != null && _refreshToken!.isNotEmpty);

  static List<File> _legacySessionFiles() {
    final paths = <String>{'spendhike_session.json'};
    try {
      paths.add(
        '${Directory.current.path}${Platform.pathSeparator}spendhike_session.json',
      );
    } catch (_) {}
    try {
      paths.add(
        '${Directory.systemTemp.path}${Platform.pathSeparator}spendhike_session.json',
      );
    } catch (_) {}
    return paths.map(File.new).toList();
  }

  static Future<bool> init() async {
    _token = await _storage.read(key: _accessTokenKey);
    _refreshToken = await _storage.read(key: _refreshTokenKey);
    final storedUser = await _storage.read(key: _userDataKey);
    if (storedUser != null) {
      final decodedUser = jsonDecode(storedUser);
      if (decodedUser is Map) {
        _userData = Map<String, dynamic>.from(decodedUser);
      }
    }

    if (isLoggedIn) {
      await _removeLegacySessionFiles();
      return true;
    }

    for (final file in _legacySessionFiles()) {
      try {
        if (!await file.exists()) continue;
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map &&
            decoded['token'] is String &&
            (decoded['token'] as String).isNotEmpty) {
          final user = decoded['user'] is Map
              ? Map<String, dynamic>.from(decoded['user'] as Map)
              : null;
          await saveSession(
            decoded['token'] as String,
            user,
            refreshToken: decoded['refreshToken'] as String?,
          );
          if (await file.exists()) await file.delete();
          return true;
        }
        await file.delete();
      } catch (error) {
        debugPrint('[SessionManager] Could not migrate a legacy session file: $error');
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          debugPrint('[SessionManager] Could not remove a legacy session file.');
        }
      }
    }
    return false;
  }

  static Future<void> saveSession(
    String token,
    Map<String, dynamic>? user, {
    String? refreshToken,
  }) async {
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _storage.write(key: _refreshTokenKey, value: refreshToken);
      _refreshToken = refreshToken;
    } else {
      await _storage.delete(key: _refreshTokenKey);
      _refreshToken = null;
    }
    await _storage.write(key: _accessTokenKey, value: token);
    _token = token;
    if (user != null) {
      await _storage.write(key: _userDataKey, value: jsonEncode(user));
      _userData = user;
    } else {
      await _storage.delete(key: _userDataKey);
      _userData = null;
    }
    await _removeLegacySessionFiles();
  }

  static Future<void> clearSession() async {
    await _storage.delete(key: _accessTokenKey);
    await _storage.delete(key: _refreshTokenKey);
    await _storage.delete(key: _userDataKey);
    _token = null;
    _refreshToken = null;
    _userData = null;
    await _removeLegacySessionFiles();
  }

  static Future<void> _removeLegacySessionFiles() async {
    for (final file in _legacySessionFiles()) {
      try {
        if (await file.exists()) await file.delete();
      } catch (error) {
        debugPrint('[SessionManager] Could not remove a legacy session file: $error');
      }
    }
  }
}
