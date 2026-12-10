import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../repositories/api_repository.dart';
import 'roles.dart';

class AuthUser {
  final String id;
  final String username;
  final String role;
  final String name;
  const AuthUser({
    required this.id,
    required this.username,
    required this.role,
    required this.name,
  });
  String get displayName => name.isNotEmpty ? name : username;
  String get roleLabel => roleLabels[role] ?? role;
  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
    id: (json['id'] ?? '').toString(),
    username: (json['username'] ?? '').toString(),
    role: (json['role'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'role': role,
    'name': name,
  };
}

/// Хранит токены и пользователя, восстанавливает сессию после перезагрузки,
/// обновляет access-токен и следит за временем сессии (неактивность и общая
/// длительность).
class AuthController extends ChangeNotifier implements TokenStore {
  late final ApiRepository api;
  AuthController({ApiRepository? repository}) {
    api = repository ?? ApiRepository(tokenStore: this);
  }

  // Лимиты сессии. Можно менять для демонстрации.
  static const Duration inactivityLimit = Duration(minutes: 3);
  static const Duration inactivityWarningLead = Duration(seconds: 30);
  static const Duration maxSessionDuration = Duration(minutes: 15);

  static const _kAccess = 'auth_access_token';
  static const _kRefresh = 'auth_refresh_token';
  static const _kUser = 'auth_user';
  static const _kLoggedInAt = 'auth_logged_in_at';

  String? _accessToken;
  String? _refreshToken;
  AuthUser? _user;
  DateTime? _loggedInAt;
  DateTime _lastActivity = DateTime.now();
  bool _warningActive = false;
  Future<bool>? _refreshing;
  Timer? _ticker;

  @override
  String? get accessToken => _accessToken;
  AuthUser? get user => _user;
  bool get isLoggedIn => _user != null && _accessToken != null;
  bool get warningActive => _warningActive;

  /// Сколько секунд осталось до выхода по неактивности (для обратного отсчёта).
  int get secondsToInactivityLogout {
    final left = inactivityLimit - DateTime.now().difference(_lastActivity);
    return left.inSeconds.clamp(0, inactivityLimit.inSeconds);
  }

  /// Восстановление сессии из localStorage (shared_preferences). Пользователь
  /// остаётся в системе после перезагрузки страницы, пока токены валидны.
  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    _accessToken = prefs.getString(_kAccess);
    _refreshToken = prefs.getString(_kRefresh);
    final userJson = prefs.getString(_kUser);
    if (userJson != null && userJson.isNotEmpty) {
      try {
        _user = AuthUser.fromJson(
          Map<String, dynamic>.from(jsonDecode(userJson) as Map),
        );
      } catch (_) {
        _user = null;
      }
    }
    final loggedAt = prefs.getInt(_kLoggedInAt);
    _loggedInAt = loggedAt == null ? null : DateTime.fromMillisecondsSinceEpoch(loggedAt);
    _lastActivity = DateTime.now();
    if (isLoggedIn) _startTicker();
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_accessToken != null) {
      await prefs.setString(_kAccess, _accessToken!);
    } else {
      await prefs.remove(_kAccess);
    }
    if (_refreshToken != null) {
      await prefs.setString(_kRefresh, _refreshToken!);
    } else {
      await prefs.remove(_kRefresh);
    }
    if (_user != null) {
      await prefs.setString(_kUser, jsonEncode(_user!.toJson()));
    } else {
      await prefs.remove(_kUser);
    }
    if (_loggedInAt != null) {
      await prefs.setInt(_kLoggedInAt, _loggedInAt!.millisecondsSinceEpoch);
    } else {
      await prefs.remove(_kLoggedInAt);
    }
  }

  Future<void> login(String username, String password) async {
    final data = await api.login(username, password);
    _applySession(data);
    notifyListeners();
  }

  Future<void> register(String username, String password, String name) async {
    await api.register(username, password, name);
  }

  void _applySession(Map<String, dynamic> data) {
    _accessToken = data['access_token']?.toString();
    _refreshToken = data['refresh_token']?.toString();
    final u = data['user'];
    _user = u is Map ? AuthUser.fromJson(Map<String, dynamic>.from(u)) : null;
    _loggedInAt = DateTime.now();
    _lastActivity = DateTime.now();
    _warningActive = false;
    _startTicker();
    _persist();
  }

  Future<void> logout() async {
    _accessToken = null;
    _refreshToken = null;
    _user = null;
    _loggedInAt = null;
    _warningActive = false;
    _stopTicker();
    await _persist();
    notifyListeners();
  }

  @override
  Future<bool> refresh() {
    if (_refreshToken == null || _refreshToken!.isEmpty) {
      return Future.value(false);
    }
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    try {
      final data = await api.refreshToken(_refreshToken!);
      final token = data['access_token']?.toString();
      if (token == null || token.isEmpty) return false;
      _accessToken = token;
      await _persist();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void expireSession() {
    logout();
  }

  /// Отмечает действие пользователя — сбрасывает таймер неактивности и
  /// снимает предупреждение.
  void activate() {
    _lastActivity = DateTime.now();
    if (_warningActive) {
      _warningActive = false;
      notifyListeners();
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _checkSession());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _checkSession() {
    if (!isLoggedIn) return;
    final now = DateTime.now();
    final inactiveFor = now.difference(_lastActivity);
    final sessionAge = _loggedInAt == null
        ? Duration.zero
        : now.difference(_loggedInAt!);
    // Общая длительность сессии истекает независимо от активности.
    if (sessionAge >= maxSessionDuration) {
      logout();
      return;
    }
    if (inactiveFor >= inactivityLimit) {
      logout();
      return;
    }
    if (inactiveFor >= inactivityLimit - inactivityWarningLead &&
        !_warningActive) {
      _warningActive = true;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _stopTicker();
    super.dispose();
  }
}
