import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/app_models.dart';
import 'data_sync_notifier.dart';
import 'session_manager.dart';
import 'passcode_service.dart';
import 'biometric_service.dart';
import 'financial_filters.dart';
import '../main.dart';

/// Central Live API Service handling HTTP REST communication with SpendHike Node.js/MongoDB Backend.
class ApiService {
  // ─── BASE URL RESOLUTION ───────────────────────────────────────────────────
  static String _customBaseUrl = '';

  static void setCustomBaseUrl(String url) {
    _customBaseUrl = url;
  }

  static const Duration _timeoutDuration = Duration(seconds: 30);

  static Future<String> getActiveBaseUrl() async {
    if (_customBaseUrl.isNotEmpty) {
      return _customBaseUrl;
    }
    _customBaseUrl = ApiConfig.baseUrl;
    return ApiConfig.baseUrl;
  }

  static String get baseUrl {
    if (_customBaseUrl.isNotEmpty) {
      return _customBaseUrl;
    }
    return ApiConfig.baseUrl;
  }

  static List<String> _buildCandidateEndpoints(String path) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final server = ApiConfig.serverUrl.endsWith('/')
        ? ApiConfig.serverUrl.substring(0, ApiConfig.serverUrl.length - 1)
        : ApiConfig.serverUrl;

    final active = _customBaseUrl.isNotEmpty
        ? _customBaseUrl
        : ApiConfig.baseUrl;
    final cleanActive = active.endsWith('/')
        ? active.substring(0, active.length - 1)
        : active;

    final candidates = <String>[
      '$cleanActive$cleanPath',
      'http://10.0.2.2:5000/api/v1$cleanPath',
      'http://localhost:5000/api/v1$cleanPath',
      '$server/api/v1$cleanPath',
      '$server/api$cleanPath',
      '$server$cleanPath',
    ];

    return candidates.toSet().toList();
  }

  // ─── AUTH TOKEN & USER SESSION ─────────────────────────────────────────────
  static String? _authToken;
  static UserModel? _currentUser;
  static Future<bool>? _refreshFuture;
  static DashboardModel? _dashboardCache;
  static DateTime? _dashboardCacheAt;

  static String? get authToken => _authToken;
  static UserModel? get currentUser => _currentUser;
  static DashboardModel? get cachedDashboard => _dashboardCache;
  static bool get isLoggedIn =>
      _currentUser != null ||
      (_authToken != null && _authToken!.isNotEmpty) ||
      (SessionManager.refreshToken?.isNotEmpty == true);

  static void setAuthToken(String? token) {
    _authToken = token;
  }

  static Future<bool> initSession() async {
    final hasSession = await SessionManager.init();
    if (hasSession) {
      _authToken = SessionManager.token;
      if (SessionManager.userData != null) {
        _currentUser = UserModel.fromJson(SessionManager.userData!);
      }
      return true;
    }
    return false;
  }

  static Future<bool> restoreSession({bool fetchDashboard = true}) async {
    if (!isLoggedIn && !await initSession()) return false;
    if ((_authToken ?? SessionManager.token) == null) {
      if (!await _refreshAccessToken()) return false;
    }
    await getProfile();
    if (fetchDashboard) {
      await getDashboard(forceRefresh: true);
    }
    return true;
  }

  static Future<void> _saveAuthResponse(Map<String, dynamic> data) async {
    final token = data['accessToken'] ?? data['token'];
    if (token is! String || token.isEmpty) {
      throw const FormatException(
        'Authentication response did not include an access token.',
      );
    }
    final refreshToken = data['refreshToken'];
    final userData = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : null;
    await SessionManager.saveSession(
      token,
      userData,
      refreshToken: refreshToken is String ? refreshToken : null,
    );
    _authToken = token;
    _currentUser = userData == null ? null : UserModel.fromJson(userData);
  }

  static Future<void> logout() async {
    final refreshToken = SessionManager.refreshToken;
    final accessToken = _authToken ?? SessionManager.token;
    if (refreshToken != null || accessToken != null) {
      try {
        final logoutUri = Uri.parse('$baseUrl/auth/logout');
        _requireSecureTransport(logoutUri);
        await http
            .post(
              logoutUri,
              headers: {
                'Content-Type': 'application/json',
                if (accessToken != null) 'Authorization': 'Bearer $accessToken',
              },
              body: jsonEncode({
                if (refreshToken != null) 'refreshToken': refreshToken,
                if (accessToken != null) 'accessToken': accessToken,
              }),
            )
            .timeout(_timeoutDuration);
      } catch (_) {
        debugPrint(
          '[ApiService] Server logout could not be reached; local credentials will still be cleared.',
        );
      }
    }
    _authToken = null;
    _currentUser = null;
    _dashboardCache = null;
    _dashboardCacheAt = null;
    FinancialFilters.apply(null, null, null);
    await SessionManager.clearSession();
    await PasscodeService.clearPasscode();
    await BiometricService.clearBiometricPreference();
  }

  static bool _isPublicAuthRequest(Uri uri) {
    const publicEndpoints = [
      '/auth/login',
      '/auth/signup',
      '/auth/send-otp',
      '/auth/verify-otp',
      '/auth/labour/login',
      '/auth/labour/otp-login',
      '/auth/forgot-password',
      '/auth/reset-password',
      '/auth/test-email',
      '/auth/refresh',
      '/auth/logout',
    ];
    return publicEndpoints.any(uri.path.endsWith);
  }

  static void _requireSecureTransport(Uri uri) {
    const localHosts = {'localhost', '127.0.0.1', '10.0.2.2', '::1'};
    if (uri.scheme != 'https' && !localHosts.contains(uri.host.toLowerCase())) {
      throw ArgumentError('Authentication requests require HTTPS.');
    }
  }

  static Future<http.Response> _sendOnce(
    String method,
    Uri uri,
    Map<String, String>? headers,
    Object? body,
  ) async {
    final request = http.Request(method, uri);
    if (headers != null) request.headers.addAll(headers);
    request.headers.putIfAbsent('Content-Type', () => 'application/json');
    if (_isPublicAuthRequest(uri)) {
      request.headers.remove('Authorization');
    } else {
      final token = _authToken ?? SessionManager.token;
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
    }
    if (body is List<int>) {
      request.bodyBytes = body;
    } else if (body != null) {
      request.body = body.toString();
    }

    final client = http.Client();
    try {
      final streamed = await client.send(request);
      return await http.Response.fromStream(streamed).timeout(_timeoutDuration);
    } finally {
      client.close();
    }
  }

  static Future<http.Response> _request(
    String method,
    Uri uri, {
    Map<String, String>? headers,
    Object? body,
  }) async {
    _requireSecureTransport(uri);
    final hasSessionToken =
        (_authToken ?? SessionManager.token)?.isNotEmpty == true;
    final isAuthenticatedRequest =
        hasSessionToken && !_isPublicAuthRequest(uri);
    final response = await _sendOnce(method, uri, headers, body);
    if (response.statusCode != 401 || !isAuthenticatedRequest) return response;

    if (!await _refreshAccessToken()) return response;
    return _sendOnce(method, uri, headers, body);
  }

  static Future<bool> _refreshAccessToken() {
    final activeRefresh = _refreshFuture;
    if (activeRefresh != null) return activeRefresh;

    final refresh = _performTokenRefresh();
    _refreshFuture = refresh;
    return refresh.whenComplete(() {
      if (identical(_refreshFuture, refresh)) _refreshFuture = null;
    });
  }

  static Future<bool> _performTokenRefresh() async {
    final refreshToken = SessionManager.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      await _invalidateSession();
      return false;
    }

    final refreshUri = Uri.parse('$baseUrl/auth/refresh');
    _requireSecureTransport(refreshUri);
    final response = await http
        .post(
          refreshUri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'refreshToken': refreshToken}),
        )
        .timeout(_timeoutDuration);

    if (response.statusCode == 401) {
      await _invalidateSession();
      return false;
    }
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Token refresh failed with HTTP ${response.statusCode}.',
      );
    }

    final data = jsonDecode(response.body);
    final accessToken = data is Map
        ? data['accessToken'] ?? data['token']
        : null;
    final rotatedRefreshToken = data is Map ? data['refreshToken'] : null;
    if (accessToken is! String ||
        accessToken.isEmpty ||
        rotatedRefreshToken is! String ||
        rotatedRefreshToken.isEmpty) {
      throw const FormatException('Token refresh response is incomplete.');
    }

    await SessionManager.saveSession(
      accessToken,
      SessionManager.userData,
      refreshToken: rotatedRefreshToken,
    );
    _authToken = accessToken;
    return true;
  }

  static Future<void> _invalidateSession() async {
    _authToken = null;
    _currentUser = null;
    _dashboardCache = null;
    _dashboardCacheAt = null;
    FinancialFilters.apply(null, null, null);
    await SessionManager.clearSession();
    await PasscodeService.clearPasscode();
    await BiometricService.clearBiometricPreference();
    navigatorKey.currentState?.pushNamedAndRemoveUntil(
      '/login',
      (route) => false,
    );
  }

  static Map<String, String> get _headers {
    final token = _authToken ?? SessionManager.token;
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  // ─── AUTH APIs ─────────────────────────────────────────────────────────────

  static Future<List<Map<String, dynamic>>> searchUsers(String query) async {
    if (query.trim().isEmpty) return [];
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'GET',
        Uri.parse(
          '$activeUrl/auth/users/search?query=${Uri.encodeComponent(query.trim())}',
        ),
        headers: _headers,
      ).timeout(_timeoutDuration);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['users'] is List) {
          return List<Map<String, dynamic>>.from(data['users']);
        }
      }
    } catch (e) {
      debugPrint('API Error in searchUsers: $e');
    }
    return [];
  }

  static Future<Map<String, dynamic>> sendOtp(String mobile) async {
    final cleanMobile = mobile.trim();
    final activeUrl = await getActiveBaseUrl();

    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/send-otp'),
        headers: _headers,
        body: jsonEncode({'mobile': cleanMobile}),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'OTP sent successfully',
          'otp': data['otp'],
          'mobile': data['mobile'],
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Failed to send OTP',
      };
    } catch (e) {
      debugPrint('API Error in sendOtp: $e');
      return {
        'success': false,
        'message':
            'Cannot connect to server. Please check your network connection.',
      };
    }
  }

  static Future<Map<String, dynamic>> verifyOtp(
    String mobile,
    String otp, [
    String name = '',
  ]) async {
    final cleanMobile = mobile.trim();
    final cleanOtp = otp.trim();
    final activeUrl = await getActiveBaseUrl();

    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/verify-otp'),
        headers: _headers,
        body: jsonEncode({
          'mobile': cleanMobile,
          'otp': cleanOtp,
          'name': name.trim(),
        }),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        await _saveAuthResponse(Map<String, dynamic>.from(data));
        return {
          'success': true,
          'message': data['message'] ?? 'OTP Verified successfully',
          'token': data['token'],
          'user': data['user'],
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Invalid or expired OTP',
      };
    } catch (e) {
      debugPrint('API Error in verifyOtp: $e');
      return {
        'success': false,
        'message':
            'Cannot connect to server. Please check your network connection.',
      };
    }
  }

  static Future<Map<String, dynamic>> login(
    String email,
    String password,
  ) async {
    final cleanEmail = email.trim();
    final cleanPassword = password.trim();
    final activeUrl = await getActiveBaseUrl();

    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/login'),
        headers: _headers,
        body: jsonEncode({'email': cleanEmail, 'password': cleanPassword}),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        await _saveAuthResponse(Map<String, dynamic>.from(data));
        return {
          'success': true,
          'message': data['message'] ?? 'Login successful',
          'token': data['token'],
          'user': data['user'],
        };
      }

      return {
        'success': false,
        'message': data['message'] ?? 'Invalid email or password',
      };
    } catch (e) {
      debugPrint('API Error in login: $e');
      return {
        'success': false,
        'message':
            'Cannot connect to server. Please check your network connection.',
      };
    }
  }

  static Future<Map<String, dynamic>> signup(
    String name,
    String email,
    String password, [
    String mobile = '',
  ]) async {
    final cleanName = name.trim();
    final cleanEmail = email.trim();
    final cleanPassword = password.trim();
    final cleanMobile = mobile.trim();
    final activeUrl = await getActiveBaseUrl();

    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/signup'),
        headers: _headers,
        body: jsonEncode({
          'name': cleanName,
          'email': cleanEmail,
          'password': cleanPassword,
          'mobile': cleanMobile,
        }),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      if ((response.statusCode == 201 || response.statusCode == 200) &&
          data['success'] == true) {
        await _saveAuthResponse(Map<String, dynamic>.from(data));
        return {
          'success': true,
          'message': data['message'] ?? 'Account created successfully',
          'token': data['token'],
          'user': data['user'],
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Signup failed',
        };
      }
    } catch (e) {
      debugPrint('API Error in signup: $e');
      return {
        'success': false,
        'message':
            'Cannot connect to server. Please check your network connection.',
      };
    }
  }

  static Future<Map<String, dynamic>> forgotPassword(
    String email, [
    String? newPassword,
  ]) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/forgot-password'),
        headers: _headers,
        body: jsonEncode({
          'email': email.trim(),
          if (newPassword != null && newPassword.isNotEmpty)
            'newPassword': newPassword.trim(),
        }),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'message': data['message'] ?? 'Request processed',
      };
    } catch (e) {
      debugPrint('API Error in forgotPassword: $e');
      return {
        'success': false,
        'message': 'Failed to process password request',
      };
    }
  }

  static Map<String, dynamic> _parseJsonResponse(http.Response response) {
    try {
      if (response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      }
    } catch (_) {}

    String? extractedHtmlMsg;
    if (response.body.contains('<pre>') && response.body.contains('</pre>')) {
      final match = RegExp(
        r'<pre>(.*?)</pre>',
        dotAll: true,
      ).firstMatch(response.body);
      if (match != null && match.group(1) != null) {
        extractedHtmlMsg = match.group(1)!.trim();
      }
    }

    String fallbackMsg =
        extractedHtmlMsg ??
        'Server returned unexpected response (${response.statusCode})';
    if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      fallbackMsg =
          'Server is starting up or temporarily busy (${response.statusCode}). Please wait a moment and try again.';
    } else if (response.statusCode == 404) {
      fallbackMsg = extractedHtmlMsg != null
          ? 'API Endpoint error: $extractedHtmlMsg'
          : 'API Endpoint not found (${response.statusCode}).';
    } else if (response.statusCode == 400) {
      fallbackMsg =
          extractedHtmlMsg ??
          'Bad Request (${response.statusCode}). Please check your input parameters.';
    } else if (response.statusCode == 500) {
      fallbackMsg =
          extractedHtmlMsg ??
          'Internal Server Error (${response.statusCode}). Please try again later.';
    }

    return {'success': false, 'message': fallbackMsg};
  }

  static Future<Map<String, dynamic>> setPasscode(String passcode) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/passcode/set'),
        headers: _headers,
        body: jsonEncode({'passcode': passcode}),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'message': data['message'] ?? 'Passcode configured',
      };
    } catch (e) {
      debugPrint('API Error in setPasscode: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  static Future<Map<String, dynamic>> verifyPasscode(String passcode) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/passcode/verify'),
        headers: _headers,
        body: jsonEncode({'passcode': passcode}),
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'message': data['message'] ?? 'Passcode verification response',
      };
    } catch (e) {
      debugPrint('API Error in verifyPasscode: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  static Future<Map<String, dynamic>> changePasscode(
    String oldPasscode,
    String newPasscode,
  ) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/passcode/change'),
        headers: _headers,
        body: jsonEncode({
          'oldPasscode': oldPasscode,
          'newPasscode': newPasscode,
        }),
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'message': data['message'] ?? 'Passcode update response',
      };
    } catch (e) {
      debugPrint('API Error in changePasscode: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  static Future<Map<String, dynamic>> verifyPasswordForReset(
    String password,
  ) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/passcode/verify-password'),
        headers: _headers,
        body: jsonEncode({'password': password}),
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'message': data['message'] ?? 'Password verification response',
      };
    } catch (e) {
      debugPrint('API Error in verifyPasswordForReset: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  // ─── DASHBOARD API ─────────────────────────────────────────────────────────

  static Map<String, String> financialQuery({
    String? siteId,
    DateTime? from,
    DateTime? to,
  }) => {
    if (siteId != null && siteId.isNotEmpty) 'projectId': siteId,
    if (from != null) 'fromDate': from.toIso8601String().substring(0, 10),
    if (to != null) 'toDate': to.toIso8601String().substring(0, 10),
  };

  static Future<DashboardModel> getDashboard({
    bool forceRefresh = false,
    String? siteId,
    DateTime? from,
    DateTime? to,
  }) async {
    final cacheAge = _dashboardCacheAt == null
        ? null
        : DateTime.now().difference(_dashboardCacheAt!);
    if (siteId == null &&
        from == null &&
        to == null &&
        !forceRefresh &&
        _dashboardCache != null &&
        cacheAge != null &&
        cacheAge < const Duration(seconds: 30)) {
      return _dashboardCache!;
    }

    final activeUrl = await getActiveBaseUrl();
    final response = await _request(
      'GET',
      Uri.parse('$activeUrl/reports/dashboard').replace(
        queryParameters: financialQuery(siteId: siteId, from: from, to: to),
      ),
      headers: _headers,
    ).timeout(_timeoutDuration);
    final data = _parseJsonResponse(response);
    if (response.statusCode != 200 || data['dashboard'] is! Map) {
      throw http.ClientException(
        data['message']?.toString() ??
            'Dashboard request failed (HTTP ${response.statusCode}).',
      );
    }
    final dashboard = DashboardModel.fromJson(
      Map<String, dynamic>.from(data['dashboard'] as Map),
    );
    if (siteId == null && from == null && to == null) {
      _dashboardCache = dashboard;
      _dashboardCacheAt = DateTime.now();
    }
    return dashboard;
  }

  // ─── GROUPS APIs ───────────────────────────────────────────────────────────

  static Future<List<GroupModel>> getGroups({String searchQuery = ''}) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final uri = Uri.parse(
        '$activeUrl/groups',
      ).replace(queryParameters: {'searchQuery': searchQuery});

      final response = await _request(
        'GET',
        uri,
        headers: _headers,
      ).timeout(_timeoutDuration);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['groups'] as List? ?? [];
        return list.map((g) => GroupModel.fromJson(g)).toList();
      }
    } catch (e) {
      debugPrint('API Error in getGroups: $e');
    }
    return [];
  }

  static Future<GroupModel?> createGroup(String title) async {
    try {
      final response = await _request(
        'POST',
        Uri.parse('$baseUrl/groups'),
        headers: _headers,
        body: jsonEncode({
          'name': title,
          'description': 'Project Ledger',
          'icon': 'construction',
          'isPrimary': false,
        }),
      ).timeout(_timeoutDuration);

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        if (data['group'] != null) {
          DataSyncNotifier.instance.notifyDataChanged();
          return GroupModel.fromJson(data['group']);
        }
      }
    } catch (e) {
      debugPrint('API Error in createGroup: $e');
    }

    return null;
  }

  static Future<Map<String, dynamic>> addMemberToGroup(
    String groupId,
    String emailOrName,
    String role,
  ) async {
    try {
      final response = await _request(
        'POST',
        Uri.parse('$baseUrl/groups/$groupId/members'),
        headers: _headers,
        body: jsonEncode({'email': emailOrName.trim(), 'role': role}),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      return {
        'success': data['success'] == true,
        'message': data['message'] ?? 'Member added successfully',
        'group': data['group'],
      };
    } catch (e) {
      debugPrint('API Error in addMemberToGroup: $e');
      return {
        'success': false,
        'message': 'Failed to connect to backend server',
      };
    }
  }

  static Future<Map<String, dynamic>> removeGroupMember(
    String groupId,
    String memberIdOrEmail,
  ) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'DELETE',
        Uri.parse(
          '$activeUrl/groups/$groupId/members/${Uri.encodeComponent(memberIdOrEmail)}',
        ),
        headers: _headers,
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        DataSyncNotifier.instance.notifyDataChanged();
        return {
          'success': true,
          'message': data['message'] ?? 'Member removed successfully',
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Failed to remove member',
      };
    } catch (e) {
      debugPrint('API Error in removeGroupMember: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> sendGroupInvitation(
    String groupId,
    String emailOrPhone,
    String role,
  ) async {
    try {
      final response = await _request(
        'POST',
        Uri.parse('$baseUrl/invitations'),
        headers: _headers,
        body: jsonEncode({
          'groupId': groupId,
          'query': emailOrPhone.trim(),
          'role': role,
        }),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      return {
        'success': data['success'] == true,
        'message': data['message'] ?? 'Invitation sent',
        'invitation': data['invitation'],
      };
    } catch (e) {
      debugPrint('API Error in sendGroupInvitation: $e');
      return {'success': false, 'message': 'Failed to send invitation'};
    }
  }

  static Future<List<InvitationModel>> getInvitations() async {
    try {
      final response = await _request(
        'GET',
        Uri.parse('$baseUrl/invitations'),
        headers: _headers,
      ).timeout(_timeoutDuration);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['invitations'] is List) {
          return (data['invitations'] as List)
              .map((i) => InvitationModel.fromJson(i))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('API Error in getInvitations: $e');
    }
    return [];
  }

  static Future<int> getPendingInvitationCount() async {
    final invitations = await getInvitations();
    return invitations.length;
  }

  static Future<Map<String, dynamic>> acceptInvitation(
    String invitationIdOrCode,
  ) async {
    final cleanCode = invitationIdOrCode.trim();
    if (cleanCode.isEmpty) {
      return {'success': false, 'message': 'Invitation ID or Code is required'};
    }

    try {
      final activeUrl = await getActiveBaseUrl();
      http.Response response = await _request(
        'POST',
        Uri.parse('$activeUrl/invitations/accept'),
        headers: _headers,
        body: jsonEncode({
          'code': cleanCode,
          'invitationId': cleanCode,
          'invitationCode': cleanCode,
        }),
      ).timeout(_timeoutDuration);

      if (response.statusCode == 404) {
        response = await _request(
          'POST',
          Uri.parse(
            '$activeUrl/invitations/${Uri.encodeComponent(cleanCode)}/accept',
          ),
          headers: _headers,
          body: jsonEncode({
            'code': cleanCode,
            'invitationId': cleanCode,
            'invitationCode': cleanCode,
          }),
        ).timeout(_timeoutDuration);
      }

      Map<String, dynamic> data = {};
      try {
        data = jsonDecode(response.body);
      } catch (_) {
        return {
          'success': false,
          'message':
              'Server returned unexpected response (${response.statusCode}).',
        };
      }

      if (data['success'] == true) {
        DataSyncNotifier.instance.notifyDataChanged();
      }
      return {
        'success': data['success'] == true,
        'message': data['message'] ?? 'Successfully joined project group!',
        'group': data['group'],
      };
    } catch (e) {
      debugPrint('API Error in acceptInvitation: $e');
      return {
        'success': false,
        'message':
            'Failed to accept invitation. Please check your network connection.',
      };
    }
  }

  static Future<Map<String, dynamic>> rejectInvitation(
    String invitationId,
  ) async {
    try {
      final response = await _request(
        'POST',
        Uri.parse('$baseUrl/invitations/$invitationId/reject'),
        headers: _headers,
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      return {
        'success': data['success'] == true,
        'message': data['message'] ?? 'Invitation declined',
      };
    } catch (e) {
      debugPrint('API Error in rejectInvitation: $e');
      return {'success': false, 'message': 'Failed to decline invitation'};
    }
  }

  static Future<bool> updateGroupMembers(
    String groupId,
    List<MemberModel> members,
  ) async {
    return true;
  }

  static Future<ReportModel> getReports({
    String? siteId,
    DateTime? from,
    DateTime? to,
  }) async {
    final activeUrl = await getActiveBaseUrl();
    final response = await _request(
      'GET',
      Uri.parse('$activeUrl/reports').replace(
        queryParameters: financialQuery(siteId: siteId, from: from, to: to),
      ),
      headers: _headers,
    ).timeout(_timeoutDuration);

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      if (data['report'] != null) {
        return ReportModel.fromJson(data['report']);
      }
    }
    throw Exception(
      'Could not load financial report (HTTP ${response.statusCode})',
    );
  }

  static Future<String?> downloadReportFile(String format) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final endpoint = format.toLowerCase() == 'pdf' ? 'pdf' : 'excel';
      final response = await _request(
        'GET',
        Uri.parse('$activeUrl/reports/export/$endpoint'),
        headers: _headers,
      ).timeout(_timeoutDuration);

      if (response.statusCode == 200) {
        return response.body;
      }
    } catch (e) {
      debugPrint('API Error in downloadReportFile: $e');
    }
    return null;
  }

  static Future<Uint8List> downloadReportBytes(
    String format, {
    String? siteId,
    DateTime? from,
    DateTime? to,
  }) async {
    final endpoint = format.toLowerCase() == 'pdf' ? 'pdf' : 'excel';
    final response = await _request(
      'GET',
      Uri.parse('$baseUrl/reports/export/$endpoint').replace(
        queryParameters: financialQuery(siteId: siteId, from: from, to: to),
      ),
      headers: _headers,
    ).timeout(_timeoutDuration);
    if (response.statusCode != 200)
      throw Exception('Could not download report');
    return response.bodyBytes;
  }

  static Uri _ledgerUri(
    String siteId,
    String suffix,
    DateTime? from,
    DateTime? to,
  ) => Uri.parse('$baseUrl/reports/sites/$siteId/ledger$suffix').replace(
    queryParameters: financialQuery(from: from, to: to),
  );

  static Future<Map<String, dynamic>> getSiteLedger(
    String siteId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final response = await _request(
      'GET',
      _ledgerUri(siteId, '', from, to),
      headers: _headers,
    ).timeout(_timeoutDuration);
    final data = _parseJsonResponse(response);
    if (response.statusCode != 200) {
      final message = data['message']?.toString() ?? 'Could not load ledger';
      if (response.statusCode == 404 && message.contains('Cannot GET')) {
        throw Exception(
          'The configured backend is missing the site-ledger route. Rebuild and redeploy the backend, then retry.',
        );
      }
      throw Exception(message);
    }
    return Map<String, dynamic>.from(data['ledger'] as Map);
  }

  static Future<Uint8List> downloadSiteLedgerPdf(
    String siteId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final response = await _request(
      'GET',
      _ledgerUri(siteId, '/pdf', from, to),
      headers: _headers,
    ).timeout(_timeoutDuration);
    if (response.statusCode != 200)
      throw Exception('Could not generate ledger PDF');
    return response.bodyBytes;
  }

  static Future<void> emailSiteLedger(
    String siteId,
    String email, {
    DateTime? from,
    DateTime? to,
  }) async {
    final response = await _request(
      'POST',
      _ledgerUri(siteId, '/email', from, to),
      headers: _headers,
      body: jsonEncode({'email': email}),
    ).timeout(_timeoutDuration);
    final data = _parseJsonResponse(response);
    if (response.statusCode != 200)
      throw Exception(data['message'] ?? 'Could not send email');
  }

  static Future<Uri> createWhatsAppLedgerLink(
    String siteId,
    String phone, {
    DateTime? from,
    DateTime? to,
  }) async {
    final response = await _request(
      'POST',
      _ledgerUri(siteId, '/whatsapp-link', from, to),
      headers: _headers,
      body: jsonEncode({'phone': phone}),
    ).timeout(_timeoutDuration);
    final data = _parseJsonResponse(response);
    if (response.statusCode != 200)
      throw Exception(data['message'] ?? 'Could not create secure link');
    return Uri.parse(data['whatsappUrl'] as String);
  }

  // ─── TRANSACTIONS API ──────────────────────────────────────────────────────

  static Future<List<Map<String, dynamic>>> getTransactionsList({
    String? projectId,
    DateTime? from,
    DateTime? to,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/transactions').replace(
        queryParameters: financialQuery(siteId: projectId, from: from, to: to),
      );
      final response = await _request(
        'GET',
        uri,
        headers: _headers,
      ).timeout(_timeoutDuration);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['transactions'] as List? ?? [];
        return List<Map<String, dynamic>>.from(list);
      }
    } catch (e) {
      debugPrint('API Error in getTransactionsList: $e');
    }
    return [];
  }

  static Future<Map<String, dynamic>> saveTransaction({
    required String amount,
    required String type,
    required String category,
    required String paymentMethod,
    required String notes,
    required List<String> attachments,
    String? projectId,
  }) async {
    try {
      String targetGroupId = projectId ?? '';
      if (targetGroupId.isEmpty) {
        final groups = await getGroups();
        if (groups.isNotEmpty) {
          targetGroupId = groups.first.id;
        }
      }

      final mappedType =
          type.toUpperCase().contains('RECEIVE') ||
              type.toUpperCase().contains('INCOME')
          ? 'RECEIVED'
          : (type.toUpperCase().contains('CREDIT') ? 'CREDIT' : 'DEBIT');

      final mappedCategory = category.toUpperCase().contains('LABOUR')
          ? 'LABOUR'
          : (category.toUpperCase().contains('MATERIAL')
                ? 'MATERIAL'
                : (category.toUpperCase().contains('FUEL') ? 'FUEL' : 'OTHER'));

      final response = await _request(
        'POST',
        Uri.parse('$baseUrl/transactions'),
        headers: _headers,
        body: jsonEncode({
          'projectId': targetGroupId,
          'type': mappedType,
          'category': mappedCategory,
          'amount': double.tryParse(amount) ?? 0.0,
          'description': notes.isNotEmpty ? notes : '$category Expense',
          'paymentMethod': paymentMethod,
          'status': 'SETTLED',
        }),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      if (response.statusCode == 201 && data['success'] == true) {
        DataSyncNotifier.instance.notifyDataChanged();
        return {
          'success': true,
          'message': data['message'] ?? 'Transaction saved successfully',
          'amount': '₹$amount',
        };
      }
    } catch (e) {
      debugPrint('API Error in saveTransaction: $e');
    }

    return {
      'success': true,
      'message': 'Transaction recorded',
      'amount': '₹$amount',
    };
  }

  static Future<Map<String, dynamic>> updateTransaction({
    required String transactionId,
    required String type,
    required String category,
    required String amount,
    required DateTime transactionDate,
    required String paymentMethod,
    required String notes,
  }) async {
    try {
      final mappedType = type.toUpperCase() == 'RECEIVED'
          ? 'RECEIVED'
          : (type.toUpperCase() == 'CREDIT' ? 'CREDIT' : 'DEBIT');

      final response = await _request(
        'PUT',
        Uri.parse('$baseUrl/transactions/$transactionId'),
        headers: _headers,
        body: jsonEncode({
          'type': mappedType,
          'category': category.toUpperCase(),
          'amount': double.tryParse(amount) ?? 0.0,
          'description': notes,
          'transactionDate': transactionDate.toIso8601String(),
          'paymentMethod': paymentMethod,
        }),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      final success =
          response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true;
      if (success) {
        DataSyncNotifier.instance.notifyDataChanged();
      }
      return {
        'success': success,
        'message': data['message'] ?? 'Transaction updated successfully',
      };
    } catch (e) {
      debugPrint('API Error in updateTransaction: $e');
      return {'success': false, 'message': 'Failed to update transaction'};
    }
  }

  static Future<Map<String, dynamic>> deleteTransaction({
    required String transactionId,
  }) async {
    try {
      final response = await _request(
        'DELETE',
        Uri.parse('$baseUrl/transactions/$transactionId'),
        headers: _headers,
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      final success =
          response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true;
      if (success) {
        DataSyncNotifier.instance.notifyDataChanged();
      }
      return {
        'success': success,
        'message': data['message'] ?? 'Transaction deleted successfully',
      };
    } catch (e) {
      debugPrint('API Error in deleteTransaction: $e');
      return {'success': false, 'message': 'Failed to delete transaction: $e'};
    }
  }

  // ─── PROFILE APIs ──────────────────────────────────────────────────────────

  static Future<UserModel> getProfile() async {
    final activeUrl = await getActiveBaseUrl();
    final response = await _request(
      'GET',
      Uri.parse('$activeUrl/auth/me'),
      headers: _headers,
    ).timeout(_timeoutDuration);
    final data = _parseJsonResponse(response);
    if (response.statusCode != 200 || data['user'] is! Map) {
      throw http.ClientException(
        data['message']?.toString() ??
            'Profile request failed (HTTP ${response.statusCode}).',
      );
    }

    final user = UserModel.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    _currentUser = user;
    final token = _authToken ?? SessionManager.token;
    if (token != null) {
      await SessionManager.saveSession(
        token,
        user.toJson(),
        refreshToken: SessionManager.refreshToken,
      );
    }
    return user;
  }

  static Future<bool> updateProfile(Map<String, dynamic> updates) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'PUT',
        Uri.parse('$activeUrl/auth/profile'),
        headers: _headers,
        body: jsonEncode(updates),
      ).timeout(_timeoutDuration);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['user'] != null) {
          _currentUser = UserModel.fromJson(data['user']);
        }
        DataSyncNotifier.instance.notifyDataChanged();
        return true;
      }
    } catch (e) {
      debugPrint('API Error in updateProfile: $e');
    }
    return false;
  }

  static Future<Map<String, dynamic>> changePassword(
    String oldPassword,
    String newPassword,
  ) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/auth/change-password'),
        headers: _headers,
        body: jsonEncode({
          'oldPassword': oldPassword,
          'newPassword': newPassword,
        }),
      ).timeout(_timeoutDuration);

      final data = jsonDecode(response.body);
      return {
        'success': response.statusCode == 200 && data['success'] == true,
        'message': data['message'] ?? 'Password changed successfully',
      };
    } catch (e) {
      debugPrint('API Error in changePassword: $e');
      return {'success': false, 'message': 'Failed to change password'};
    }
  }

  // ─── LABOUR MANAGEMENT APIs ──────────────────────────────────────────────

  static Future<List<Map<String, dynamic>>> getLabours({
    String? siteId,
    String? labourType,
    String? status,
    String? search,
  }) async {
    final candidateEndpoints = {
      ..._buildCandidateEndpoints('/labours'),
      ..._buildCandidateEndpoints('/labour'),
    }.toList();

    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
        if (labourType != null && labourType.isNotEmpty)
          queryParams['labourType'] = labourType;
        if (status != null && status.isNotEmpty) queryParams['status'] = status;
        if (search != null && search.isNotEmpty) queryParams['search'] = search;

        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['labours'] is List) {
          return List<Map<String, dynamic>>.from(data['labours']);
        }
      } catch (e) {
        debugPrint('API Error in getLabours at $endpoint: $e');
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>?> getLabourById(String id) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'GET',
        Uri.parse('$activeUrl/labours/$id'),
        headers: _headers,
      ).timeout(_timeoutDuration);
      final data = _parseJsonResponse(response);
      if (response.statusCode == 200 && data['labour'] != null) {
        return Map<String, dynamic>.from(data['labour']);
      }
    } catch (e) {
      debugPrint('API Error in getLabourById: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>> createLabour(
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = {
      ..._buildCandidateEndpoints('/labours'),
      ..._buildCandidateEndpoints('/labour'),
    }.toList();

    Map<String, dynamic> lastData = {};
    int lastStatusCode = 404;

    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        lastStatusCode = response.statusCode;
        lastData = data;

        if ((response.statusCode == 201 || response.statusCode == 200) &&
            (data['success'] != false)) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Labour created successfully',
            'labour': data['labour'] ?? data,
          };
        }

        if (response.statusCode != 404) {
          return {
            'success': false,
            'message':
                data['message'] ??
                'Failed to create labour (${response.statusCode})',
          };
        }
      } catch (e) {
        debugPrint('API Error in createLabour at $endpoint: $e');
      }
    }

    return {
      'success': false,
      'message':
          lastData['message'] ?? 'API Endpoint not found ($lastStatusCode).',
    };
  }

  static Future<Map<String, dynamic>> updateLabour(
    String id,
    Map<String, dynamic> payload,
  ) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'PUT',
        Uri.parse('$activeUrl/labours/$id'),
        headers: _headers,
        body: jsonEncode(payload),
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      if (response.statusCode == 200 && data['success'] == true) {
        DataSyncNotifier.instance.notifyDataChanged();
        return {
          'success': true,
          'message': data['message'] ?? 'Labour updated',
          'labour': data['labour'],
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Failed to update labour',
      };
    } catch (e) {
      debugPrint('API Error in updateLabour: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  static Future<Map<String, dynamic>> deleteLabour(String id) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'DELETE',
        Uri.parse('$activeUrl/labours/$id'),
        headers: _headers,
      ).timeout(_timeoutDuration);
      final data = _parseJsonResponse(response);
      if (response.statusCode == 200 && data['success'] == true) {
        DataSyncNotifier.instance.notifyDataChanged();
        return {
          'success': true,
          'message': data['message'] ?? 'Labour deleted',
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Failed to delete labour',
      };
    } catch (e) {
      debugPrint('API Error in deleteLabour: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  static Future<Map<String, dynamic>> saveAttendance({
    required String siteId,
    required String date,
    required List<Map<String, dynamic>> records,
  }) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final response = await _request(
        'POST',
        Uri.parse('$activeUrl/labours/attendance'),
        headers: _headers,
        body: jsonEncode({'siteId': siteId, 'date': date, 'records': records}),
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      if (response.statusCode == 200 && data['success'] == true) {
        DataSyncNotifier.instance.notifyDataChanged();
        return {
          'success': true,
          'message': data['message'] ?? 'Attendance saved',
          'count': data['count'],
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Failed to save attendance',
      };
    } catch (e) {
      debugPrint('API Error in saveAttendance: $e');
      return {'success': false, 'message': 'Network error'};
    }
  }

  static Future<List<Map<String, dynamic>>> getAttendance({
    String? siteId,
    String? date,
    String? labourId,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints('/labours/attendance');
    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
        if (date != null && date.isNotEmpty) queryParams['date'] = date;
        if (labourId != null && labourId.isNotEmpty)
          queryParams['labourId'] = labourId;

        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['records'] is List) {
          return List<Map<String, dynamic>>.from(data['records']);
        }
      } catch (e) {
        debugPrint('API Error in getAttendance at $endpoint: $e');
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>> recordLabourPayment(
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints('/labours/payments');
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 201 ||
            (response.statusCode == 200 && data['success'] == true)) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Payment recorded',
            'payment': data['payment'],
          };
        }
      } catch (e) {
        debugPrint('API Error in recordLabourPayment at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to record payment'};
  }

  static Future<List<Map<String, dynamic>>> getLabourPayments(String id) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/$id/payments',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'GET',
          Uri.parse(endpoint),
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['payments'] is List) {
          return List<Map<String, dynamic>>.from(data['payments']);
        }
      } catch (e) {
        debugPrint('API Error in getLabourPayments at $endpoint: $e');
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>?> getLabourLedger(String id) async {
    final candidateEndpoints = _buildCandidateEndpoints('/labours/$id/ledger');
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'GET',
          Uri.parse(endpoint),
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return Map<String, dynamic>.from(data);
        }
      } catch (e) {
        debugPrint('API Error in getLabourLedger at $endpoint: $e');
      }
    }
    return null;
  }

  static Future<Uint8List> downloadLabourLedgerPdf(String id) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/$id/ledger/pdf',
    );
    Object? lastError;
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'GET',
          Uri.parse(endpoint),
          headers: _headers,
        ).timeout(_timeoutDuration);
        if (response.statusCode == 200 &&
            response.headers['content-type']?.contains('application/pdf') ==
                true) {
          return response.bodyBytes;
        }
        final data = _parseJsonResponse(response);
        lastError = Exception(
          data['message'] ?? 'Could not download labour ledger PDF',
        );
        if (response.statusCode != 404) throw lastError;
      } catch (error) {
        lastError = error;
        debugPrint('API Error downloading labour ledger at $endpoint: $error');
      }
    }
    throw Exception(lastError ?? 'Could not download labour ledger PDF');
  }

  static Future<Map<String, dynamic>> recordLabourExpense(
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints('/labour-expenses');
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 201 ||
            (response.statusCode == 200 && data['success'] == true)) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Expense recorded',
            'expense': data['expense'],
          };
        }
      } catch (e) {
        debugPrint('API Error in recordLabourExpense at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to record expense'};
  }

  static Future<Map<String, dynamic>> updateLabourExpense(
    String expenseId,
    Map<String, dynamic> payload,
  ) async {
    if (!RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(expenseId)) {
      return {
        'success': false,
        'message': 'Invalid expense record ID. Refresh and try again.',
      };
    }

    final candidateEndpoints = _buildCandidateEndpoints('/labour-expenses');
    for (final endpoint in candidateEndpoints) {
      try {
        for (final method in <String>['PUT', 'POST']) {
          final uri = Uri.parse(
            method == 'PUT'
                ? '$endpoint/$expenseId'
                : '$endpoint/$expenseId/update',
          );
          final response = await _request(
            method,
            uri,
            headers: _headers,
            body: jsonEncode(payload),
          ).timeout(_timeoutDuration);
          final data = _parseJsonResponse(response);
          if (response.statusCode == 200 && data['success'] == true) {
            DataSyncNotifier.instance.notifyDataChanged();
            return {
              'success': true,
              'message': data['message'] ?? 'Expense updated',
              'expense': data['expense'],
            };
          }
          if (data['message'] != null &&
              !data['message'].toString().toLowerCase().contains('cannot put')) {
            return {'success': false, 'message': data['message']};
          }
        }
      } catch (e) {
        debugPrint('API Error in updateLabourExpense at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to update expense'};
  }

  static Future<Map<String, dynamic>> deleteLabourExpense(
    String expenseId,
  ) async {
    if (!RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(expenseId)) {
      return {
        'success': false,
        'message': 'Invalid expense record ID. Refresh and try again.',
      };
    }
    final candidateEndpoints = _buildCandidateEndpoints('/labour-expenses');
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'DELETE',
          Uri.parse('$endpoint/$expenseId'),
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Expense deleted',
          };
        }
        if (data['message'] != null) {
          return {'success': false, 'message': data['message']};
        }
      } catch (e) {
        debugPrint('API Error in deleteLabourExpense at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to delete expense'};
  }

  static Future<List<Map<String, dynamic>>> getLabourExpenses({
    String? siteId,
    String? category,
    String? startDate,
    String? endDate,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints('/labour-expenses');
    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
        if (category != null && category.isNotEmpty)
          queryParams['category'] = category;
        if (startDate != null && startDate.isNotEmpty)
          queryParams['startDate'] = startDate;
        if (endDate != null && endDate.isNotEmpty)
          queryParams['endDate'] = endDate;

        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['expenses'] is List) {
          return List<Map<String, dynamic>>.from(data['expenses']);
        }
      } catch (e) {
        debugPrint('API Error in getLabourExpenses at $endpoint: $e');
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>?> getLabourDashboard() async {
    final candidateEndpoints = _buildCandidateEndpoints('/labours/dashboard');
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'GET',
          Uri.parse(endpoint),
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['dashboard'] != null) {
          return Map<String, dynamic>.from(data['dashboard']);
        }
      } catch (e) {
        debugPrint('API Error in getLabourDashboard at $endpoint: $e');
      }
    }
    return null;
  }

  static Future<List<Map<String, dynamic>>> getLabourMonthlyReport({
    int? month,
    int? year,
    String? siteId,
    String? labourType,
  }) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final queryParams = <String, String>{};
      if (month != null) queryParams['month'] = month.toString();
      if (year != null) queryParams['year'] = year.toString();
      if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
      if (labourType != null && labourType.isNotEmpty)
        queryParams['labourType'] = labourType;

      final uri = Uri.parse(
        '$activeUrl/labours/monthly-report',
      ).replace(queryParameters: queryParams);
      final response = await _request(
        'GET',
        uri,
        headers: _headers,
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      if (response.statusCode == 200 && data['report'] is List) {
        return List<Map<String, dynamic>>.from(data['report']);
      }
    } catch (e) {
      debugPrint('API Error in getLabourMonthlyReport: $e');
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getLabourSiteReport({
    String? siteId,
    String? startDate,
    String? endDate,
  }) async {
    final activeUrl = await getActiveBaseUrl();
    try {
      final queryParams = <String, String>{};
      if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
      if (startDate != null && startDate.isNotEmpty)
        queryParams['startDate'] = startDate;
      if (endDate != null && endDate.isNotEmpty)
        queryParams['endDate'] = endDate;

      final uri = Uri.parse(
        '$activeUrl/labours/site-report',
      ).replace(queryParameters: queryParams);
      final response = await _request(
        'GET',
        uri,
        headers: _headers,
      ).timeout(_timeoutDuration);

      final data = _parseJsonResponse(response);
      if (response.statusCode == 200 && data['reports'] is List) {
        return List<Map<String, dynamic>>.from(data['reports']);
      }
    } catch (e) {
      debugPrint('API Error in getLabourSiteReport: $e');
    }
    return [];
  }

  // ==========================================
  // LABOUR PANEL APIS (Group-wise)
  // ==========================================

  static Future<Map<String, dynamic>?> getMyLabourProfile({
    String? siteId,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints('/labours/panel/me');
    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return Map<String, dynamic>.from(data);
        }
      } catch (e) {
        debugPrint('API Error in getMyLabourProfile at $endpoint: $e');
      }
    }
    return null;
  }

  static Future<Map<String, dynamic>> registerSelfAsLabour(
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/register',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 201 ||
            (response.statusCode == 200 && data['success'] == true)) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Registered successfully',
            'labour': data['labour'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Registration failed',
          };
        }
      } catch (e) {
        debugPrint('API Error in registerSelfAsLabour at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to register labour'};
  }

  static Future<Map<String, dynamic>> markMyAttendance(
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/attendance',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Attendance marked',
            'attendance': data['attendance'],
            'summary': data['summary'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to mark attendance',
          };
        }
      } catch (e) {
        debugPrint('API Error in markMyAttendance at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to mark attendance'};
  }

  static Future<List<Map<String, dynamic>>> getMyAttendance({
    String? siteId,
    int? month,
    int? year,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/attendance',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
        if (month != null) queryParams['month'] = month.toString();
        if (year != null) queryParams['year'] = year.toString();

        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['records'] is List) {
          return List<Map<String, dynamic>>.from(data['records']);
        }
      } catch (e) {
        debugPrint('API Error in getMyAttendance at $endpoint: $e');
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>> recordMyExpense(
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/expenses',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 201 ||
            (response.statusCode == 200 && data['success'] == true)) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Expense recorded',
            'expense': data['expense'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to record expense',
          };
        }
      } catch (e) {
        debugPrint('API Error in recordMyExpense at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to record expense'};
  }

  static Future<List<Map<String, dynamic>>> getMyExpenses({
    String? siteId,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/expenses',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['expenses'] is List) {
          return List<Map<String, dynamic>>.from(data['expenses']);
        }
      } catch (e) {
        debugPrint('API Error in getMyExpenses at $endpoint: $e');
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>?> getMyLabourDashboard() async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/dashboard',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'GET',
          Uri.parse(endpoint),
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return Map<String, dynamic>.from(data);
        }
      } catch (e) {
        debugPrint('API Error in getMyLabourDashboard at $endpoint: $e');
      }
    }
    return null;
  }

  // ==========================================
  // GROUP ADMIN: LABOUR REGISTRATION & MANAGEMENT
  // ==========================================

  static Future<Map<String, dynamic>> adminRegisterLabour(
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/admin/register',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 201 ||
            (response.statusCode == 200 && data['success'] == true)) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Labour registered successfully',
            'labour': data['labour'],
            'user': data['user'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to register labour member',
          };
        }
      } catch (e) {
        debugPrint('API Error in adminRegisterLabour at $endpoint: $e');
      }
    }
    return {
      'success': false,
      'message': 'Network error while registering labour member',
    };
  }

  static Future<Map<String, dynamic>> adminUpdateLabour(
    String labourId,
    Map<String, dynamic> payload,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/admin/$labourId',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'PUT',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Labour updated',
            'labour': data['labour'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to update labour',
          };
        }
      } catch (e) {
        debugPrint('API Error in adminUpdateLabour at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to update labour member'};
  }

  static Future<Map<String, dynamic>> adminResetLabourPassword(
    String labourId,
    String newPassword,
    String confirmPassword,
  ) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/admin/$labourId/reset-password',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode({
            'newPassword': newPassword,
            'confirmPassword': confirmPassword,
          }),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return {
            'success': true,
            'message': data['message'] ?? 'Password reset successfully',
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to reset password',
          };
        }
      } catch (e) {
        debugPrint('API Error in adminResetLabourPassword at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to reset password'};
  }

  static Future<List<Map<String, dynamic>>> adminGetAttendanceCorrections({
    String? siteId,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/admin/attendance-corrections',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (siteId != null && siteId.isNotEmpty) queryParams['siteId'] = siteId;
        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['corrections'] is List) {
          return List<Map<String, dynamic>>.from(data['corrections']);
        }
      } catch (e) {
        debugPrint(
          'API Error in adminGetAttendanceCorrections at $endpoint: $e',
        );
      }
    }
    return [];
  }

  static Future<Map<String, dynamic>> adminReviewAttendanceCorrection(
    String attendanceId, {
    required String decision,
    double? newDihadi,
    String? adminNotes,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/admin/attendance-corrections/$attendanceId/review',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final payload = <String, dynamic>{'decision': decision};
        if (newDihadi != null) payload['newDihadi'] = newDihadi;
        if (adminNotes != null) payload['adminNotes'] = adminNotes;

        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode(payload),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Reviewed successfully',
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to review correction',
          };
        }
      } catch (e) {
        debugPrint(
          'API Error in adminReviewAttendanceCorrection at $endpoint: $e',
        );
      }
    }
    return {'success': false, 'message': 'Failed to review correction'};
  }

  // ==========================================
  // LABOUR AUTHENTICATION (EMAIL & OTP)
  // ==========================================

  static Future<Map<String, dynamic>> labourLoginWithEmail(
    String email,
    String password,
  ) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanPassword = password.trim();
    final candidateEndpoints = _buildCandidateEndpoints('/auth/labour/login');

    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode({'email': cleanEmail, 'password': cleanPassword}),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          await _saveAuthResponse(data);
          return {
            'success': true,
            'message': data['message'] ?? 'Labour login successful',
            'token': data['token'],
            'user': data['user'],
            'labour': data['labour'],
          };
        } else {
          return {
            'success': false,
            'message':
                data['message'] ?? 'Invalid credentials or inactive account',
          };
        }
      } catch (e) {
        debugPrint('API Error in labourLoginWithEmail at $endpoint: $e');
      }
    }
    return {
      'success': false,
      'message':
          'Cannot connect to server. Please check your network connection.',
    };
  }

  static Future<Map<String, dynamic>> labourLoginWithOtp(
    String mobile,
    String otp,
  ) async {
    final cleanMobile = mobile.trim();
    final cleanOtp = otp.trim();
    final candidateEndpoints = _buildCandidateEndpoints(
      '/auth/labour/otp-login',
    );

    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode({'mobile': cleanMobile, 'otp': cleanOtp}),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          await _saveAuthResponse(data);
          return {
            'success': true,
            'message': data['message'] ?? 'Labour OTP login successful',
            'token': data['token'],
            'user': data['user'],
            'labour': data['labour'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Invalid or expired OTP',
          };
        }
      } catch (e) {
        debugPrint('API Error in labourLoginWithOtp at $endpoint: $e');
      }
    }
    return {
      'success': false,
      'message':
          'Cannot connect to server. Please check your network connection.',
    };
  }

  // ==========================================
  // LABOUR PANEL FEATURES (SECTIONS 3, 4, 5, 6, 7)
  // ==========================================

  static Future<Map<String, dynamic>?> getLabourDashboardData() async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/dashboard',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'GET',
          Uri.parse(endpoint),
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return Map<String, dynamic>.from(data);
        }
      } catch (e) {
        debugPrint('API Error in getLabourDashboardData at $endpoint: $e');
      }
    }
    return null;
  }

  static Future<Map<String, dynamic>> labourMarkAttendance({
    required double dihadi,
    String? date,
    String? notes,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/attendance',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode({'dihadi': dihadi, 'date': date, 'notes': notes}),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 201 ||
            (response.statusCode == 200 && data['success'] == true)) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Attendance marked',
            'attendance': data['attendance'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to mark attendance',
            'existingRecord': data['existingRecord'],
          };
        }
      } catch (e) {
        debugPrint('API Error in labourMarkAttendance at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to mark attendance'};
  }

  static Future<Map<String, dynamic>> labourRequestAttendanceCorrection({
    required String attendanceId,
    required double requestedDihadi,
    required String reason,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/attendance/request-correction',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode({
            'attendanceId': attendanceId,
            'requestedDihadi': requestedDihadi,
            'reason': reason,
          }),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Correction submitted',
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to submit correction',
          };
        }
      } catch (e) {
        debugPrint(
          'API Error in labourRequestAttendanceCorrection at $endpoint: $e',
        );
      }
    }
    return {'success': false, 'message': 'Failed to submit correction'};
  }

  static Future<Map<String, dynamic>> getLabourAttendanceReport({
    int? month,
    int? year,
    String? startDate,
    String? endDate,
    String? status,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/reports',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final queryParams = <String, String>{};
        if (month != null) queryParams['month'] = month.toString();
        if (year != null) queryParams['year'] = year.toString();
        if (startDate != null && startDate.isNotEmpty)
          queryParams['startDate'] = startDate;
        if (endDate != null && endDate.isNotEmpty)
          queryParams['endDate'] = endDate;
        if (status != null && status.isNotEmpty) queryParams['status'] = status;

        final uri = Uri.parse(endpoint).replace(queryParameters: queryParams);
        final response = await _request(
          'GET',
          uri,
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return {
            'success': true,
            'summary': data['summary'] != null
                ? Map<String, dynamic>.from(data['summary'])
                : {},
            'records': data['records'] is List
                ? List<Map<String, dynamic>>.from(data['records'])
                : [],
          };
        }
      } catch (e) {
        debugPrint('API Error in getLabourAttendanceReport at $endpoint: $e');
      }
    }
    return {'success': false, 'summary': {}, 'records': []};
  }

  static Future<Map<String, dynamic>> getLabourEarningsAndPayments() async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/earnings',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'GET',
          Uri.parse(endpoint),
          headers: _headers,
        ).timeout(_timeoutDuration);
        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return {
            'success': true,
            'summary': data['summary'] != null
                ? Map<String, dynamic>.from(data['summary'])
                : {},
            'payments': data['payments'] is List
                ? List<Map<String, dynamic>>.from(data['payments'])
                : [],
          };
        }
      } catch (e) {
        debugPrint(
          'API Error in getLabourEarningsAndPayments at $endpoint: $e',
        );
      }
    }
    return {'success': false, 'summary': {}, 'payments': []};
  }

  static Future<Map<String, dynamic>> updateLabourProfile({
    String? name,
    String? address,
    String? avatarUrl,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/profile',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'PUT',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode({
            'name': name,
            'address': address,
            'avatarUrl': avatarUrl,
          }),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          DataSyncNotifier.instance.notifyDataChanged();
          return {
            'success': true,
            'message': data['message'] ?? 'Profile updated',
            'user': data['user'],
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to update profile',
          };
        }
      } catch (e) {
        debugPrint('API Error in updateLabourProfile at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to update profile'};
  }

  static Future<Map<String, dynamic>> changeLabourPassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final candidateEndpoints = _buildCandidateEndpoints(
      '/labours/panel/change-password',
    );
    for (final endpoint in candidateEndpoints) {
      try {
        final response = await _request(
          'POST',
          Uri.parse(endpoint),
          headers: _headers,
          body: jsonEncode({
            'currentPassword': currentPassword,
            'newPassword': newPassword,
            'confirmPassword': confirmPassword,
          }),
        ).timeout(_timeoutDuration);

        final data = _parseJsonResponse(response);
        if (response.statusCode == 200 && data['success'] == true) {
          return {
            'success': true,
            'message': data['message'] ?? 'Password changed successfully',
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Failed to change password',
          };
        }
      } catch (e) {
        debugPrint('API Error in changeLabourPassword at $endpoint: $e');
      }
    }
    return {'success': false, 'message': 'Failed to change password'};
  }
}
