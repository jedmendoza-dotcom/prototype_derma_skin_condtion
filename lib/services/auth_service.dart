import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class RegisterData {
  final String firstName;
  final String lastName;
  final String middleName;
  final String contact;
  final int age;
  final String email;
  final String username;
  final String password;
  final bool consent;
  final String? captchaToken;
  final String? captchaAnswer;
  final String? otpToken;

  const RegisterData({
    required this.firstName,
    required this.lastName,
    required this.middleName,
    required this.contact,
    required this.age,
    required this.email,
    required this.username,
    required this.password,
    this.consent = true,
    this.captchaToken,
    this.captchaAnswer,
    this.otpToken,
  });

  Map<String, dynamic> toJson() => {
        'first_name': firstName,
        'last_name': lastName,
        'middle_name': middleName,
        'contact_number': contact,
        'age': age,
        'email': email,
        'username': username,
        'password': password,
        'consent': consent,
        if (captchaToken != null) 'captcha_token': captchaToken,
        if (captchaAnswer != null) 'captcha_answer': captchaAnswer,
        if (otpToken != null) 'otp_token': otpToken,
      };
}

class AuthResult {
  final bool ok;
  final String? message;
  final String? username;

  /// True when the failure was not a wrong password (server down, rate
  /// limited, CAPTCHA mismatch...). These must not count toward lockout.
  final bool networkError;
  final int? lockedSeconds;
  final int? attemptsLeft;

  const AuthResult.success(this.username)
      : ok = true,
        message = null,
        networkError = false,
        lockedSeconds = null,
        attemptsLeft = null;

  const AuthResult.failure(
    this.message, {
    this.networkError = false,
    this.lockedSeconds,
    this.attemptsLeft,
  })  : ok = false,
        username = null;
}

class OtpSendResult {
  final bool ok;
  final String? message;
  final String? maskedEmail;
  final int cooldownSeconds;
  final int resendsLeft;
  final String? devCode;

  const OtpSendResult({
    required this.ok,
    this.message,
    this.maskedEmail,
    this.cooldownSeconds = 60,
    this.resendsLeft = 0,
    this.devCode,
  });
}

class OtpVerifyResult {
  final bool ok;
  final String? message;
  final String? token;

  const OtpVerifyResult({required this.ok, this.message, this.token});
}

class ForgotLookupResult {
  final bool ok;
  final bool found;
  final String username;
  final String? displayName;
  final bool hasEmail;
  final String? maskedEmail;
  final String message;

  const ForgotLookupResult({
    required this.ok,
    required this.found,
    required this.username,
    this.displayName,
    this.hasEmail = false,
    this.maskedEmail,
    required this.message,
  });
}

class UserProfile {
  final int userId;
  final String username;
  final String firstName;
  final String lastName;
  final String? middleName;
  final String? contactNumber;
  final int? age;
  final String? email;
  final String role;
  final String authProvider;
  final String? bio;
  final bool hasAvatar;
  final String? avatarUrl;

  const UserProfile({
    required this.userId,
    required this.username,
    required this.firstName,
    required this.lastName,
    this.middleName,
    this.contactNumber,
    this.age,
    this.email,
    required this.role,
    this.authProvider = 'local',
    this.bio,
    this.hasAvatar = false,
    this.avatarUrl,
  });

  String get fullName => '$firstName $lastName'.trim();

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        userId: (j['user_id'] as num?)?.toInt() ?? 0,
        username: (j['username'] ?? '').toString(),
        firstName: (j['first_name'] ?? '').toString(),
        lastName: (j['last_name'] ?? '').toString(),
        middleName: j['middle_name'] as String?,
        contactNumber: j['contact_number'] as String?,
        age: (j['age'] as num?)?.toInt(),
        email: j['email'] as String?,
        role: (j['role'] ?? 'patient').toString(),
        authProvider: (j['auth_provider'] ?? 'local').toString(),
        bio: j['bio'] as String?,
        hasAvatar: j['has_avatar'] == true,
        avatarUrl: j['avatar_url'] as String?,
      );
}

class AuthService {
  /// false = call your FastAPI backend at [baseUrl]
  /// true  = fake in-memory accounts for offline demo testing
  static const bool useMock = false;

  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    if (kIsWeb) return 'http://localhost:8000';
    return (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS)
        ? 'http://localhost:8000'
        : 'http://10.0.2.2:8000'; // 10.0.2.2 = Android emulator loopback
  }

  static const _storage = FlutterSecureStorage();
  static const _kUser = 'session_user';
  static const _kRole = 'session_role';
  static const _kRefresh = 'session_refresh'; // the long-lived token (remember me)
  static const _kExpiry = 'session_expiry';
  static const _kOldToken = 'session_token'; // older versions of this app stored it here

  // The short-lived access token (15 minutes) lives only in memory.
  static String? _access;
  static DateTime? _accessExpiry;
  static String? _refresh;
  static String _role = 'patient';
  static UserProfile? _profile;
  static final ValueNotifier<Uint8List?> avatarNotifier =
      ValueNotifier<Uint8List?>(null);

  static String get currentRole => _role;
  static bool get isAdmin => _role == 'administrator';
  static bool get isReviewer => _role == 'medical_reviewer';
  static UserProfile? get currentProfile => _profile;
  static Uint8List? get avatarBytes => avatarNotifier.value;

  static final Map<String, String> _mockUsers = {'demo': 'Demo@1234'};

  /// A valid access token for calling the API, or null if the user must sign in
  /// again. Refreshes it automatically when it is about to expire.
  static Future<String?> getAccessToken() async {
    if (useMock) return 'mock-token';

    final access = _access;
    final expiry = _accessExpiry;
    if (access != null &&
        expiry != null &&
        DateTime.now().isBefore(expiry.subtract(const Duration(seconds: 30)))) {
      return access;
    }

    final refresh = _refresh;
    if (refresh == null) return null;
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': refresh}),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _setAccess(data['access_token'], data['expires_in']);
        final nextRefresh = data['refresh_token'];
        if (nextRefresh is String && nextRefresh.isNotEmpty) {
          _refresh = nextRefresh;
          final remembered = await _storage.read(key: _kRefresh);
          if (remembered != null) {
            await _storage.write(key: _kRefresh, value: nextRefresh);
          }
        }
        return _access;
      }
      if (res.statusCode == 401) {
        await _clearStored(); // session ended or was signed out elsewhere
      }
    } catch (_) {}
    return null;
  }

  static void _setAccess(dynamic token, dynamic expiresIn) {
    _access = (token ?? '').toString();
    final secs = expiresIn is int ? expiresIn : 900;
    _accessExpiry = DateTime.now().add(Duration(seconds: secs));
  }

  Future<AuthResult> login(
    String username,
    String password, {
    required bool remember,
    String? captchaToken,
    String? captchaAnswer,
  }) async {
    if (useMock) {
      await Future.delayed(const Duration(milliseconds: 700));
      final stored = _mockUsers[username.toLowerCase()];
      if (stored == null || stored != password) {
        return const AuthResult.failure('Incorrect username or password.');
      }
      return AuthResult.success(username);
    }

    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              'password': password,
              'remember_me': remember,
              if (captchaToken != null) 'captcha_token': captchaToken,
              if (captchaAnswer != null) 'captcha_answer': captchaAnswer,
            }),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final user = await _saveSession(data, fallbackUsername: username, remember: remember);
        return AuthResult.success(user);
      }
      if (res.statusCode == 400) {
        try {
          final body = jsonDecode(res.body);
          final detail = body is Map ? body['detail']?.toString() : null;
          if (detail != null && detail.isNotEmpty) {
            return AuthResult.failure(detail, networkError: true);
          }
        } catch (_) {}
        return const AuthResult.failure('Verification failed. Please check your input.', networkError: true);
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        int? left;
        try {
          final body = jsonDecode(res.body);
          final detail = body['detail'];
          if (detail is Map && detail['attempts_left'] is num) {
            left = (detail['attempts_left'] as num).toInt();
          }
        } catch (_) {}
        return AuthResult.failure('Incorrect username or password.', attemptsLeft: left);
      }
      if (res.statusCode == 423) {
        try {
          final body = jsonDecode(res.body);
          final detail = body['detail'];
          final msg = (detail is Map && detail['message'] != null)
              ? detail['message'].toString()
              : 'Too many failed attempts. Account is locked.';
          final secs = (detail is Map && detail['locked_seconds'] is num)
              ? (detail['locked_seconds'] as num).toInt()
              : 180;
          return AuthResult.failure(msg, lockedSeconds: secs);
        } catch (_) {
          return const AuthResult.failure('Account is temporarily locked.', lockedSeconds: 180);
        }
      }
      if (res.statusCode == 429) {
        return const AuthResult.failure(
            'Too many attempts. Please wait and try again.',
            networkError: true);
      }
      if (res.statusCode == 503) {
        return const AuthResult.failure(
            'Database unavailable. Please check if PostgreSQL is running.',
            networkError: true);
      }
      return AuthResult.failure('Server error (${res.statusCode}).',
          networkError: true);
    } catch (_) {
      return const AuthResult.failure(
          'Cannot reach the server. Check your connection.',
          networkError: true);
    }
  }

  static Future<String> _saveSession(
    Map<String, dynamic> data, {
    required String fallbackUsername,
    required bool remember,
  }) async {
    _setAccess(data['access_token'], data['expires_in']);
    _refresh = (data['refresh_token'] ?? '').toString();
    final userObj = data['user'];
    if (userObj is Map<String, dynamic>) {
      _profile = UserProfile.fromJson(userObj);
    }
    final resolvedUser = (userObj is Map && userObj['username'] != null)
        ? userObj['username'].toString()
        : fallbackUsername;
    final resolvedRole = (userObj is Map && userObj['role'] != null)
        ? userObj['role'].toString()
        : 'patient';
    _role = resolvedRole;

    if (remember) {
      final expiry = DateTime.now().add(const Duration(days: 7));
      await _storage.write(key: _kUser, value: resolvedUser);
      await _storage.write(key: _kRole, value: resolvedRole);
      await _storage.write(key: _kRefresh, value: _refresh);
      await _storage.write(
          key: _kExpiry, value: expiry.millisecondsSinceEpoch.toString());
    } else {
      await _clearStoredOnly();
    }
    return resolvedUser;
  }

  Future<AuthResult> register(RegisterData d) async {
    if (useMock) {
      await Future.delayed(const Duration(milliseconds: 800));
      final key = d.username.toLowerCase();
      if (_mockUsers.containsKey(key)) {
        return const AuthResult.failure('That username is already taken.');
      }
      _mockUsers[key] = d.password;
      return AuthResult.success(d.username);
    }

    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(d.toJson()),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200 || res.statusCode == 201) {
        return AuthResult.success(d.username);
      }
      if (res.statusCode == 400) {
        try {
          final errData = jsonDecode(res.body);
          if (errData is Map && errData['detail'] != null) {
            return AuthResult.failure(errData['detail'].toString());
          }
        } catch (_) {}
      }
      if (res.statusCode == 409) {
        return const AuthResult.failure('That username is already taken.');
      }
      if (res.statusCode == 422) {
        try {
          final errData = jsonDecode(res.body);
          if (errData['detail'] is List &&
              (errData['detail'] as List).isNotEmpty) {
            final firstMsg = errData['detail'][0]['msg'];
            return AuthResult.failure('Validation: $firstMsg');
          }
        } catch (_) {}
        return const AuthResult.failure(
            'Please check your details and try again.');
      }
      if (res.statusCode == 429) {
        return const AuthResult.failure('Too many registrations from this network. Please wait.');
      }
      if (res.statusCode == 503) {
        return const AuthResult.failure(
            'Database unavailable. Please check if PostgreSQL is running.');
      }
      return AuthResult.failure('Server error (${res.statusCode}).');
    } catch (_) {
      return const AuthResult.failure(
          'Cannot reach the server. Check your connection.');
    }
  }

  Future<OtpSendResult> requestRegisterOtp({
    required String email,
    String? captchaToken,
    String? captchaAnswer,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/register/request-otp'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': email,
              if (captchaToken != null) 'captcha_token': captchaToken,
              if (captchaAnswer != null) 'captcha_answer': captchaAnswer,
            }),
          )
          .timeout(const Duration(seconds: 20));
      final data = _tryDecodeMap(res.body);
      if (res.statusCode == 200 && data != null) {
        return OtpSendResult(
          ok: true,
          maskedEmail: data['masked_email'] as String?,
          cooldownSeconds: (data['cooldown_seconds'] as num?)?.toInt() ?? 60,
          resendsLeft: (data['resends_left'] as num?)?.toInt() ?? 0,
          devCode: data['dev_code'] as String?,
        );
      }
      return OtpSendResult(
        ok: false,
        message: _detailMessage(data, 'Could not send OTP (${res.statusCode}).'),
      );
    } catch (_) {
      return const OtpSendResult(
        ok: false,
        message: 'Cannot reach the server. Check your connection.',
      );
    }
  }

  Future<OtpVerifyResult> verifyRegisterOtp({
    required String email,
    required String code,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/register/verify-otp'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'code': code}),
          )
          .timeout(const Duration(seconds: 15));
      final data = _tryDecodeMap(res.body);
      if (res.statusCode == 200 && data != null && data['verified'] == true) {
        return OtpVerifyResult(
          ok: true,
          token: data['otp_token'] as String?,
        );
      }
      return OtpVerifyResult(
        ok: false,
        message: _detailMessage(data, 'OTP verification failed (${res.statusCode}).'),
      );
    } catch (_) {
      return const OtpVerifyResult(
        ok: false,
        message: 'Cannot reach the server. Check your connection.',
      );
    }
  }

  Future<ForgotLookupResult> forgotLookup({
    required String username,
    String? captchaToken,
    String? captchaAnswer,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/forgot/lookup'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              if (captchaToken != null) 'captcha_token': captchaToken,
              if (captchaAnswer != null) 'captcha_answer': captchaAnswer,
            }),
          )
          .timeout(const Duration(seconds: 15));
      final data = _tryDecodeMap(res.body);
      if (res.statusCode == 200 && data != null) {
        return ForgotLookupResult(
          ok: true,
          found: data['found'] == true,
          username: (data['username'] ?? username).toString(),
          displayName: data['display_name'] as String?,
          hasEmail: data['has_email'] == true,
          maskedEmail: data['masked_email'] as String?,
          message: (data['message'] ?? '').toString(),
        );
      }
      return ForgotLookupResult(
        ok: false,
        found: false,
        username: username,
        message: _detailMessage(data, 'Could not search account (${res.statusCode}).'),
      );
    } catch (_) {
      return ForgotLookupResult(
        ok: false,
        found: false,
        username: username,
        message: 'Cannot reach the server. Check your connection.',
      );
    }
  }

  Future<OtpSendResult> forgotRequestOtp({required String username}) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/forgot/request-otp'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'username': username}),
          )
          .timeout(const Duration(seconds: 20));
      final data = _tryDecodeMap(res.body);
      if (res.statusCode == 200 && data != null) {
        return OtpSendResult(
          ok: true,
          maskedEmail: data['masked_email'] as String?,
          cooldownSeconds: (data['cooldown_seconds'] as num?)?.toInt() ?? 60,
          resendsLeft: (data['resends_left'] as num?)?.toInt() ?? 0,
          devCode: data['dev_code'] as String?,
        );
      }
      return OtpSendResult(
        ok: false,
        message: _detailMessage(data, 'Could not send reset code (${res.statusCode}).'),
      );
    } catch (_) {
      return const OtpSendResult(
        ok: false,
        message: 'Cannot reach the server. Check your connection.',
      );
    }
  }

  Future<OtpVerifyResult> forgotVerifyOtp({
    required String username,
    required String code,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/forgot/verify-otp'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'username': username, 'code': code}),
          )
          .timeout(const Duration(seconds: 15));
      final data = _tryDecodeMap(res.body);
      if (res.statusCode == 200 && data != null && data['verified'] == true) {
        return OtpVerifyResult(
          ok: true,
          token: data['reset_token'] as String?,
        );
      }
      return OtpVerifyResult(
        ok: false,
        message: _detailMessage(data, 'OTP verification failed (${res.statusCode}).'),
      );
    } catch (_) {
      return const OtpVerifyResult(
        ok: false,
        message: 'Cannot reach the server. Check your connection.',
      );
    }
  }

  Future<String?> forgotResetPassword({
    required String username,
    required String resetToken,
    required String newPassword,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/forgot/reset-password'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'username': username,
              'reset_token': resetToken,
              'new_password': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) return null;
      final data = _tryDecodeMap(res.body);
      return _detailMessage(data, 'Could not reset password (${res.statusCode}).');
    } catch (_) {
      return 'Cannot reach the server. Check your connection.';
    }
  }

  static Map<String, dynamic>? _tryDecodeMap(String body) {
    try {
      final v = jsonDecode(body);
      if (v is Map<String, dynamic>) return v;
    } catch (_) {}
    return null;
  }

  static String _detailMessage(Map<String, dynamic>? data, String fallback) {
    if (data == null) return fallback;
    final detail = data['detail'];
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map && first['msg'] != null) return first['msg'].toString();
    }
    if (detail is Map && detail['message'] != null) {
      return detail['message'].toString();
    }
    if (detail != null) return detail.toString();
    return fallback;
  }

  Future<UserProfile?> fetchProfile() async {
    final token = await getAccessToken();
    if (token == null) return null;
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/auth/me'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _profile = UserProfile.fromJson(data);
        _role = _profile!.role;
        return _profile;
      }
    } catch (_) {}
    return null;
  }

  Future<Uint8List?> fetchAvatar() async {
    final token = await getAccessToken();
    if (token == null) return null;
    try {
      final res = await http
          .get(
            Uri.parse('$baseUrl/auth/avatar'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        avatarNotifier.value = res.bodyBytes;
        return res.bodyBytes;
      }
      if (res.statusCode == 404) {
        avatarNotifier.value = null;
      }
    } catch (_) {}
    return null;
  }

  Future<String?> uploadAvatar(
    List<int> bytes, {
    String filename = 'avatar.jpg',
  }) async {
    final token = await getAccessToken();
    if (token == null) return 'Session expired. Please sign in again.';
    try {
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/auth/avatar'),
      );
      req.headers['Authorization'] = 'Bearer $token';
      req.files.add(
        http.MultipartFile.fromBytes('photo', bytes, filename: filename),
      );
      final streamed = await req.send().timeout(const Duration(seconds: 25));
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode == 200) {
        final data = _tryDecodeMap(utf8.decode(res.bodyBytes));
        if (data != null) {
          _profile = UserProfile.fromJson(data);
        }
        await fetchAvatar();
        return null;
      }
      final data = _tryDecodeMap(utf8.decode(res.bodyBytes));
      return _detailMessage(data, 'Could not upload photo (${res.statusCode}).');
    } catch (_) {
      return 'Cannot reach the server. Check your connection.';
    }
  }

  Future<String?> updateProfile({
    required String firstName,
    required String lastName,
    required String middleName,
    required String contactNumber,
    required int age,
    String bio = '',
  }) async {
    final token = await getAccessToken();
    if (token == null) return 'Session expired. Please sign in again.';
    try {
      final res = await http
          .patch(
            Uri.parse('$baseUrl/auth/profile'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'first_name': firstName,
              'last_name': lastName,
              'middle_name': middleName.isEmpty ? null : middleName,
              'contact_number': contactNumber,
              'age': age,
              'bio': bio.trim().isEmpty ? null : bio.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        _profile = UserProfile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
        return null;
      }
      try {
        final d = jsonDecode(res.body);
        if (d is Map && d['detail'] is List && (d['detail'] as List).isNotEmpty) {
          return d['detail'][0]['msg'].toString();
        }
        if (d is Map && d['detail'] != null) return d['detail'].toString();
      } catch (_) {}
      return 'Could not update profile (${res.statusCode}).';
    } catch (_) {
      return 'Cannot reach the server. Check your connection.';
    }
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final token = await getAccessToken();
    if (token == null) return 'Session expired. Please sign in again.';
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/auth/password'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'current_password': currentPassword.isEmpty ? null : currentPassword,
              'new_password': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) return null;
      try {
        final d = jsonDecode(res.body);
        if (d is Map && d['detail'] is List && (d['detail'] as List).isNotEmpty) {
          return d['detail'][0]['msg'].toString();
        }
        if (d is Map && d['detail'] != null) return d['detail'].toString();
      } catch (_) {}
      return 'Could not update password (${res.statusCode}).';
    } catch (_) {
      return 'Cannot reach the server. Check your connection.';
    }
  }

  /// Returns the username if a "remember me" session is still valid.
  Future<String?> restoreSession() async {
    try {
      final user = await _storage.read(key: _kUser);
      final refresh = await _storage.read(key: _kRefresh);
      final exp = int.tryParse(await _storage.read(key: _kExpiry) ?? '');
      if (user == null || exp == null) return null;
      if (DateTime.now().millisecondsSinceEpoch > exp) {
        await _clearStored();
        return null;
      }
      if (refresh == null || refresh.isEmpty) {
        await _clearStored();
        return null;
      }
      _refresh = refresh;
      _role = (await _storage.read(key: _kRole)) ?? 'patient';
      return user;
    } catch (_) {
      return null;
    }
  }

  Future<void> logout() async {
    if (!useMock) {
      try {
        final token = await getAccessToken();
        if (token != null && token.isNotEmpty) {
          await http.post(
            Uri.parse('$baseUrl/auth/logout'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
          ).timeout(const Duration(seconds: 5));
        }
      } catch (_) {}
    }
    await _clearStored();
  }

  static Future<void> _clearStored() async {
    _access = null;
    _accessExpiry = null;
    _refresh = null;
    _role = 'patient';
    _profile = null;
    avatarNotifier.value = null;
    await _clearStoredOnly();
  }

  static Future<void> _clearStoredOnly() async {
    try {
      await _storage.delete(key: _kUser);
      await _storage.delete(key: _kRole);
      await _storage.delete(key: _kRefresh);
      await _storage.delete(key: _kExpiry);
      await _storage.delete(key: _kOldToken);
    } catch (_) {}
  }
}
