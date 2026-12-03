import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ReviewQueueItem {
  final int scanId;
  final String scannedAt;
  final String status;
  final String? topCondition;
  final double? topConfidence;
  final String? reviewDecision;
  final String? finalCondition;
  final String? ageGroup;
  final String? bodyArea;
  final int? itchScore;
  final String? imageQuality;
  final String? resultBasis;

  const ReviewQueueItem({
    required this.scanId,
    required this.scannedAt,
    required this.status,
    this.topCondition,
    this.topConfidence,
    this.reviewDecision,
    this.finalCondition,
    this.ageGroup,
    this.bodyArea,
    this.itchScore,
    this.imageQuality,
    this.resultBasis,
  });

  factory ReviewQueueItem.fromJson(Map<String, dynamic> j) => ReviewQueueItem(
        scanId: (j['scan_id'] as num).toInt(),
        scannedAt: (j['scanned_at'] ?? '').toString(),
        status: (j['status'] ?? 'completed').toString(),
        topCondition: j['top_condition'] as String?,
        topConfidence: (j['top_confidence'] as num?)?.toDouble(),
        reviewDecision: j['review_decision'] as String?,
        finalCondition: j['final_condition'] as String?,
        ageGroup: j['age_group'] as String?,
        bodyArea: j['body_area'] as String?,
        itchScore: (j['itch_score'] as num?)?.toInt(),
        imageQuality: j['image_quality'] as String?,
        resultBasis: j['result_basis'] as String?,
      );
}

class ReviewPrediction {
  final int rank;
  final double confidence;
  final int conditionId;
  final String code;
  final String name;
  final String category;

  const ReviewPrediction({
    required this.rank,
    required this.confidence,
    required this.conditionId,
    required this.code,
    required this.name,
    required this.category,
  });

  factory ReviewPrediction.fromJson(Map<String, dynamic> j) =>
      ReviewPrediction(
        rank: (j['rank'] as num).toInt(),
        confidence: (j['confidence'] as num).toDouble(),
        conditionId: (j['condition_id'] as num).toInt(),
        code: (j['code'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        category: (j['category'] ?? '').toString(),
      );
}

class ExistingReview {
  final int reviewId;
  final int reviewerId;
  final String decision;
  final int? finalConditionId;
  final String? finalConditionName;
  final String? comments;
  final String? reviewedAt;

  const ExistingReview({
    required this.reviewId,
    required this.reviewerId,
    required this.decision,
    this.finalConditionId,
    this.finalConditionName,
    this.comments,
    this.reviewedAt,
  });

  factory ExistingReview.fromJson(Map<String, dynamic> j) => ExistingReview(
        reviewId: (j['review_id'] as num).toInt(),
        reviewerId: (j['reviewer_id'] as num).toInt(),
        decision: (j['decision'] ?? '').toString(),
        finalConditionId: (j['final_condition_id'] as num?)?.toInt(),
        finalConditionName: j['final_condition_name'] as String?,
        comments: j['comments'] as String?,
        reviewedAt: j['reviewed_at'] as String?,
      );
}

class ReviewCaseDetail {
  final int scanId;
  final String scannedAt;
  final String status;
  final String ageGroup;
  final String durationRange;
  final int itchScore;
  final bool hasSwelling;
  final bool hasAllergy;
  final String? allergyDetails;
  final String? bodyArea;
  final String description;
  final String? imageQuality;
  final String? qualityIssue;
  final String resultBasis;
  final String resultMethod;
  final String imageUrl;
  final List<ReviewPrediction> predictions;
  final ExistingReview? review;

  const ReviewCaseDetail({
    required this.scanId,
    required this.scannedAt,
    required this.status,
    required this.ageGroup,
    required this.durationRange,
    required this.itchScore,
    required this.hasSwelling,
    required this.hasAllergy,
    this.allergyDetails,
    this.bodyArea,
    required this.description,
    this.imageQuality,
    this.qualityIssue,
    required this.resultBasis,
    required this.resultMethod,
    required this.imageUrl,
    required this.predictions,
    this.review,
  });

  factory ReviewCaseDetail.fromJson(Map<String, dynamic> j) =>
      ReviewCaseDetail(
        scanId: (j['scan_id'] as num).toInt(),
        scannedAt: (j['scanned_at'] ?? '').toString(),
        status: (j['status'] ?? 'completed').toString(),
        ageGroup: (j['age_group'] ?? '').toString(),
        durationRange: (j['duration_range'] ?? '').toString(),
        itchScore: (j['itch_score'] as num?)?.toInt() ?? 0,
        hasSwelling: j['has_swelling'] == true,
        hasAllergy: j['has_allergy'] == true,
        allergyDetails: j['allergy_details'] as String?,
        bodyArea: j['body_area'] as String?,
        description: (j['description'] ?? '').toString(),
        imageQuality: j['image_quality'] as String?,
        qualityIssue: j['quality_issue'] as String?,
        resultBasis: (j['result_basis'] ?? '').toString(),
        resultMethod: (j['result_method'] ?? '').toString(),
        imageUrl: (j['image_url'] ?? '').toString(),
        predictions: (j['predictions'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ReviewPrediction.fromJson)
            .toList(),
        review: j['review'] is Map<String, dynamic>
            ? ExistingReview.fromJson(j['review'] as Map<String, dynamic>)
            : null,
      );
}

class ReviewService {
  final String baseUrl;
  final Future<String?> Function() getToken;

  const ReviewService({required this.baseUrl, required this.getToken});

  Future<List<ReviewQueueItem>> fetchQueue({String status = 'all'}) async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Please sign in as a medical reviewer.');
    }
    final res = await http
        .get(
          Uri.parse('$baseUrl/reviews/queue?status=$status'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 403) {
      throw Exception('Medical reviewer access required.');
    }
    if (res.statusCode != 200) {
      throw Exception('Could not load review queue (${res.statusCode}).');
    }
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list
        .whereType<Map<String, dynamic>>()
        .map(ReviewQueueItem.fromJson)
        .toList();
  }

  Future<ReviewCaseDetail> fetchCase(int scanId) async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Session expired. Please sign in again.');
    }
    final res = await http
        .get(
          Uri.parse('$baseUrl/reviews/$scanId'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('Could not load case #$scanId (${res.statusCode}).');
    }
    return ReviewCaseDetail.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<Uint8List?> fetchImageBytes(int scanId) async {
    final token = await getToken();
    if (token == null) return null;
    try {
      final res = await http
          .get(
            Uri.parse('$baseUrl/scans/$scanId/image'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) return res.bodyBytes;
    } catch (_) {}
    return null;
  }

  Future<void> submitReview({
    required int scanId,
    required String decision,
    int? finalConditionId,
    String? comments,
  }) async {
    final token = await getToken();
    if (token == null) {
      throw Exception('Session expired. Please sign in again.');
    }
    final res = await http
        .post(
          Uri.parse('$baseUrl/reviews/$scanId'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'decision': decision,
            'final_condition_id': finalConditionId,
            'comments': comments,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      var msg = 'Could not save review (${res.statusCode}).';
      try {
        final b = jsonDecode(res.body);
        if (b is Map && b['detail'] != null) msg = b['detail'].toString();
      } catch (_) {}
      throw Exception(msg);
    }
  }
}
