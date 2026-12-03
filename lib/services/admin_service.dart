import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_service.dart' show OtpSendResult, OtpVerifyResult;

class AdminStats {
  final int totalUsers;
  final int activeUsers;
  final int totalScans;
  final int recentScans7d;

  const AdminStats({
    required this.totalUsers,
    required this.activeUsers,
    required this.totalScans,
    required this.recentScans7d,
  });

  factory AdminStats.fromJson(Map<String, dynamic> j) => AdminStats(
        totalUsers: (j['total_users'] as num?)?.toInt() ?? 0,
        activeUsers: (j['active_users'] as num?)?.toInt() ?? 0,
        totalScans: (j['total_scans'] as num?)?.toInt() ?? 0,
        recentScans7d: (j['recent_scans_7d'] as num?)?.toInt() ?? 0,
      );
}

class AdminConditionCount {
  final String name;
  final int count;
  const AdminConditionCount(this.name, this.count);
}

class AdminUserItem {
  final int userId;
  final String username;
  final String firstName;
  final String lastName;
  final String role;
  final String authProvider;
  final bool isActive;

  const AdminUserItem({
    required this.userId,
    required this.username,
    required this.firstName,
    required this.lastName,
    required this.role,
    required this.authProvider,
    required this.isActive,
  });

  factory AdminUserItem.fromJson(Map<String, dynamic> j) => AdminUserItem(
        userId: (j['user_id'] as num).toInt(),
        username: (j['username'] ?? '').toString(),
        firstName: (j['first_name'] ?? '').toString(),
        lastName: (j['last_name'] ?? '').toString(),
        role: (j['role'] ?? 'patient').toString(),
        authProvider: (j['auth_provider'] ?? 'local').toString(),
        isActive: j['is_active'] == true,
      );
}

class AdminAuditItem {
  final int logId;
  final String username;
  final String action;
  final String entity;
  final String createdAt;

  const AdminAuditItem({
    required this.logId,
    required this.username,
    required this.action,
    required this.entity,
    required this.createdAt,
  });

  factory AdminAuditItem.fromJson(Map<String, dynamic> j) => AdminAuditItem(
        logId: (j['log_id'] as num).toInt(),
        username: (j['username'] ?? 'system').toString(),
        action: (j['action'] ?? '').toString(),
        entity: (j['entity'] ?? '').toString(),
        createdAt: (j['created_at'] ?? '').toString(),
      );
}

class AdminScanItem {
  final int scanId;
  final int userId;
  final String? username;
  final String scannedAt;
  final String status;
  final String? topCondition;
  final double? topConfidence;
  final String? reviewDecision;
  final String? finalCondition;

  const AdminScanItem({
    required this.scanId,
    required this.userId,
    this.username,
    required this.scannedAt,
    required this.status,
    this.topCondition,
    this.topConfidence,
    this.reviewDecision,
    this.finalCondition,
  });

  factory AdminScanItem.fromJson(Map<String, dynamic> j) => AdminScanItem(
        scanId: (j['scan_id'] as num).toInt(),
        userId: (j['user_id'] as num).toInt(),
        username: j['username'] as String?,
        scannedAt: (j['scanned_at'] ?? '').toString(),
        status: (j['status'] ?? '').toString(),
        topCondition: j['top_condition'] as String?,
        topConfidence: (j['top_confidence'] as num?)?.toDouble(),
        reviewDecision: j['review_decision'] as String?,
        finalCondition: j['final_condition'] as String?,
      );
}

class AdminModelItem {
  final int modelId;
  final String name;
  final String version;
  final String? trainingData;
  final double? accuracy;
  final bool isActive;
  final String? trainedAt;

  const AdminModelItem({
    required this.modelId,
    required this.name,
    required this.version,
    this.trainingData,
    this.accuracy,
    required this.isActive,
    this.trainedAt,
  });

  factory AdminModelItem.fromJson(Map<String, dynamic> j) => AdminModelItem(
        modelId: (j['model_id'] as num).toInt(),
        name: (j['name'] ?? '').toString(),
        version: (j['version'] ?? '').toString(),
        trainingData: j['training_data'] as String?,
        accuracy: (j['accuracy'] as num?)?.toDouble(),
        isActive: j['is_active'] == true,
        trainedAt: j['trained_at'] as String?,
      );
}

class AdminLoginAttempt {
  final int attemptId;
  final String usernameTried;
  final String? ipAddress;
  final bool wasSuccessful;
  final String attemptedAt;

  const AdminLoginAttempt({
    required this.attemptId,
    required this.usernameTried,
    this.ipAddress,
    required this.wasSuccessful,
    required this.attemptedAt,
  });

  factory AdminLoginAttempt.fromJson(Map<String, dynamic> j) => AdminLoginAttempt(
        attemptId: (j['attempt_id'] as num).toInt(),
        usernameTried: (j['username_tried'] ?? '').toString(),
        ipAddress: j['ip_address'] as String?,
        wasSuccessful: j['was_successful'] == true,
        attemptedAt: (j['attempted_at'] ?? '').toString(),
      );
}

class AdminReportRow {
  final String condition;
  final String month;
  final int predictions;
  final double avgConfidence;

  const AdminReportRow({
    required this.condition,
    required this.month,
    required this.predictions,
    required this.avgConfidence,
  });

  factory AdminReportRow.fromJson(Map<String, dynamic> j) => AdminReportRow(
        condition: (j['condition'] ?? '').toString(),
        month: (j['month'] ?? '').toString(),
        predictions: (j['predictions'] as num?)?.toInt() ?? 0,
        avgConfidence: (j['avg_confidence'] as num?)?.toDouble() ?? 0.0,
      );
}

class AdminReportsBundle {
  final String dbRole;
  final List<AdminReportRow> items;
  const AdminReportsBundle({required this.dbRole, required this.items});
}

class AdminConditionItem {
  final int conditionId;
  final String code;
  final String name;
  final String category;
  final String description;
  final List<String> commonSigns;
  final String? referenceUrl;
  final String? referenceSource;
  final bool isActive;

  const AdminConditionItem({
    required this.conditionId,
    required this.code,
    required this.name,
    required this.category,
    required this.description,
    required this.commonSigns,
    this.referenceUrl,
    this.referenceSource,
    required this.isActive,
  });

  factory AdminConditionItem.fromJson(Map<String, dynamic> j) => AdminConditionItem(
        conditionId: (j['condition_id'] as num).toInt(),
        code: (j['code'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        category: (j['category'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        commonSigns: (j['common_signs'] as List? ?? []).map((e) => e.toString()).toList(),
        referenceUrl: j['reference_url'] as String?,
        referenceSource: j['reference_source'] as String?,
        isActive: j['is_active'] != false,
      );
}

class AdminOverview {
  final AdminStats stats;
  final List<AdminConditionCount> conditions;
  final List<AdminUserItem> users;
  final List<AdminAuditItem> auditLogs;

  const AdminOverview({
    required this.stats,
    required this.conditions,
    required this.users,
    required this.auditLogs,
  });
}

class AdminService {
  final String baseUrl;
  final Future<String?> Function() getToken;

  AdminService({required this.baseUrl, required this.getToken});

  Future<AdminOverview> fetchOverview() async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Please sign in as an administrator.');
    }

    final res = await http.get(
      Uri.parse('$baseUrl/admin/overview'),
      headers: {'Authorization': 'Bearer $token'},
    ).timeout(const Duration(seconds: 15));

    if (res.statusCode == 403) {
      throw Exception('Administrator access required.');
    }
    if (res.statusCode != 200) {
      throw Exception('Could not load admin dashboard (${res.statusCode}).');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final condList = (data['conditions'] as List? ?? [])
        .map((e) => AdminConditionCount(
              (e['name'] ?? '').toString(),
              (e['count'] as num?)?.toInt() ?? 0,
            ))
        .toList();
    final usersList = (data['users'] as List? ?? [])
        .map((e) => AdminUserItem.fromJson(e as Map<String, dynamic>))
        .toList();
    final logsList = (data['audit_logs'] as List? ?? [])
        .map((e) => AdminAuditItem.fromJson(e as Map<String, dynamic>))
        .toList();

    return AdminOverview(
      stats: AdminStats.fromJson((data['stats'] as Map<String, dynamic>?) ?? {}),
      conditions: condList,
      users: usersList,
      auditLogs: logsList,
    );
  }

  Future<void> setUserActive(int userId, bool active) async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Session expired. Please sign in again.');
    }
    final res = await http
        .patch(
          Uri.parse('$baseUrl/admin/users/$userId/active'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'is_active': active}),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not update user (${res.statusCode}).'));
    }
  }

  Future<void> setUserRole(int userId, String role) async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Session expired. Please sign in again.');
    }
    final res = await http
        .patch(
          Uri.parse('$baseUrl/admin/users/$userId/role'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'role': role}),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not update role (${res.statusCode}).'));
    }
  }

  /// Permanently deletes another user account (blocked for self or reviewers with signed reviews).
  Future<void> deleteUser(int userId) async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Session expired. Please sign in again.');
    }
    final res = await http
        .delete(
          Uri.parse('$baseUrl/admin/users/$userId'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not delete account (${res.statusCode}).'));
    }
  }

  /// Sends a 6-digit Gmail OTP before an administrator creates a staff/clinician account.
  Future<OtpSendResult> requestStaffOtp({
    required String email,
    String firstName = '',
  }) async {
    final token = await getToken();
    if (token == null) {
      return const OtpSendResult(ok: false, message: 'Session expired. Please sign in again.');
    }
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/admin/users/request-otp'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'first_name': firstName.trim(),
            }),
          )
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(res.body);
      if (res.statusCode == 200 && data is Map<String, dynamic>) {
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
        message: _extractError(res, 'Could not send OTP (${res.statusCode}).'),
      );
    } catch (_) {
      return const OtpSendResult(
        ok: false,
        message: 'Cannot reach the server. Check your connection.',
      );
    }
  }

  /// Verifies the 6-digit Gmail OTP for staff creation and returns a short-lived token.
  Future<OtpVerifyResult> verifyStaffOtp({
    required String email,
    required String code,
  }) async {
    final token = await getToken();
    if (token == null) {
      return const OtpVerifyResult(ok: false, message: 'Session expired. Please sign in again.');
    }
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/admin/users/verify-otp'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'code': code.trim(),
            }),
          )
          .timeout(const Duration(seconds: 15));
      final data = jsonDecode(res.body);
      if (res.statusCode == 200 && data is Map<String, dynamic> && data['verified'] == true) {
        return OtpVerifyResult(ok: true, token: data['otp_token'] as String?);
      }
      return OtpVerifyResult(
        ok: false,
        message: _extractError(res, 'OTP verification failed (${res.statusCode}).'),
      );
    } catch (_) {
      return const OtpVerifyResult(
        ok: false,
        message: 'Cannot reach the server. Check your connection.',
      );
    }
  }

  Future<void> createUser({
    required String firstName,
    required String lastName,
    required String middleName,
    required String contactNumber,
    required int age,
    required String email,
    required String username,
    required String password,
    required String role,
    String? otpToken,
  }) async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Session expired. Please sign in again.');
    }
    final res = await http
        .post(
          Uri.parse('$baseUrl/admin/users'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'first_name': firstName,
            'last_name': lastName,
            'middle_name': middleName,
            'contact_number': contactNumber,
            'age': age,
            'email': email.trim().toLowerCase(),
            'username': username,
            'password': password,
            'consent': true,
            'role': role,
            if (otpToken != null) 'otp_token': otpToken,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not create user (${res.statusCode}).'));
    }
  }

  Future<List<AdminScanItem>> fetchScans() async {
    final token = await getToken();
    if (token == null) throw Exception('Session expired.');
    final res = await http
        .get(Uri.parse('$baseUrl/admin/scans'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not load scans (${res.statusCode}).'));
    }
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list.whereType<Map<String, dynamic>>().map(AdminScanItem.fromJson).toList();
  }

  Future<List<AdminModelItem>> fetchModels() async {
    final token = await getToken();
    if (token == null) throw Exception('Session expired.');
    final res = await http
        .get(Uri.parse('$baseUrl/admin/models'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not load models (${res.statusCode}).'));
    }
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list.whereType<Map<String, dynamic>>().map(AdminModelItem.fromJson).toList();
  }

  Future<void> activateModel(int modelId) async {
    final token = await getToken();
    if (token == null) throw Exception('Session expired.');
    final res = await http
        .patch(
          Uri.parse('$baseUrl/admin/models/$modelId/activate'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not activate model (${res.statusCode}).'));
    }
  }

  Future<List<AdminLoginAttempt>> fetchLoginAttempts() async {
    final token = await getToken();
    if (token == null) throw Exception('Session expired.');
    final res = await http
        .get(Uri.parse('$baseUrl/admin/login-attempts'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not load login attempts (${res.statusCode}).'));
    }
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list.whereType<Map<String, dynamic>>().map(AdminLoginAttempt.fromJson).toList();
  }

  Future<AdminReportsBundle> fetchReports() async {
    final token = await getToken();
    if (token == null) throw Exception('Session expired.');
    final res = await http
        .get(Uri.parse('$baseUrl/admin/reports'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not load reports (${res.statusCode}).'));
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final items = (j['items'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(AdminReportRow.fromJson)
        .toList();
    return AdminReportsBundle(
      dbRole: (j['db_role'] ?? 'app_service').toString(),
      items: items,
    );
  }

  /// Fetches all skin conditions (active and inactive) for admin catalog CRUD.
  Future<List<AdminConditionItem>> fetchConditions() async {
    final token = await getToken();
    if (token == null) throw Exception('Session expired.');
    final res = await http
        .get(Uri.parse('$baseUrl/admin/conditions'), headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception(_extractError(res, 'Could not load conditions (${res.statusCode}).'));
    }
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list.whereType<Map<String, dynamic>>().map(AdminConditionItem.fromJson).toList();
  }

  /// Creates a new skin condition entry in the clinical reference catalog.
  Future<void> createCondition({
    required String code,
    required String name,
    required String category,
    required String description,
    required List<String> commonSigns,
    String? referenceUrl,
    String? referenceSource,
    bool isActive = true,
  }) =>
      _upsertCondition(
        method: 'POST',
        url: '$baseUrl/admin/conditions',
        code: code,
        name: name,
        category: category,
        description: description,
        commonSigns: commonSigns,
        referenceUrl: referenceUrl,
        referenceSource: referenceSource,
        isActive: isActive,
      );

  /// Updates an existing skin condition entry in the clinical reference catalog.
  Future<void> updateCondition(
    int conditionId, {
    required String code,
    required String name,
    required String category,
    required String description,
    required List<String> commonSigns,
    String? referenceUrl,
    String? referenceSource,
    bool isActive = true,
  }) =>
      _upsertCondition(
        method: 'PATCH',
        url: '$baseUrl/admin/conditions/$conditionId',
        code: code,
        name: name,
        category: category,
        description: description,
        commonSigns: commonSigns,
        referenceUrl: referenceUrl,
        referenceSource: referenceSource,
        isActive: isActive,
      );

  Future<void> _upsertCondition({
    required String method,
    required String url,
    required String code,
    required String name,
    required String category,
    required String description,
    required List<String> commonSigns,
    String? referenceUrl,
    String? referenceSource,
    required bool isActive,
  }) async {
    final token = await getToken();
    if (token == null) throw Exception('Session expired.');
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
    final body = jsonEncode({
      'code': code.trim().toLowerCase().replaceAll(' ', '_'),
      'name': name.trim(),
      'category': category.trim(),
      'description': description.trim(),
      'common_signs': commonSigns,
      'reference_url': (referenceUrl ?? '').trim().isEmpty ? null : referenceUrl!.trim(),
      'reference_source': (referenceSource ?? '').trim().isEmpty ? null : referenceSource!.trim(),
      'is_active': isActive,
    });
    final uri = Uri.parse(url);
    final res = await (method == 'POST'
            ? http.post(uri, headers: headers, body: body)
            : http.patch(uri, headers: headers, body: body))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200 && res.statusCode != 201) {
      throw Exception(_extractError(res, 'Could not save condition (${res.statusCode}).'));
    }
  }

  static String _extractError(http.Response res, String fallback) {
    try {
      final b = jsonDecode(res.body);
      if (b is Map && b['detail'] is List && (b['detail'] as List).isNotEmpty) {
        return b['detail'][0]['msg'].toString();
      }
      if (b is Map && b['detail'] != null) return b['detail'].toString();
    } catch (_) {}
    return fallback;
  }
}
