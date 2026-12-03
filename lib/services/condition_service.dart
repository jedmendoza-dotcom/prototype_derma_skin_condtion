import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/skin_conditions.dart';

class ConditionService {
  static IconData _iconFor(String code, String category) {
    switch (code.toLowerCase()) {
      case 'acne':
        return Icons.face_retouching_natural;
      case 'eczema':
        return Icons.water_drop_outlined;
      case 'tinea':
        return Icons.spa_outlined;
      case 'scabies':
        return Icons.pest_control_outlined;
      case 'impetigo':
        return Icons.healing_outlined;
      case 'melasma':
        return Icons.wb_sunny_outlined;
      case 'psoriasis':
        return Icons.layers_outlined;
      case 'urticaria':
        return Icons.blur_on_rounded;
      case 'folliculitis':
        return Icons.grain_rounded;
    }
    switch (category.toLowerCase()) {
      case 'fungal':
        return Icons.spa_outlined;
      case 'bacterial':
        return Icons.healing_outlined;
      case 'parasitic':
        return Icons.pest_control_outlined;
      case 'viral':
        return Icons.coronavirus_outlined;
      case 'pigmentation':
        return Icons.wb_sunny_outlined;
      case 'allergic':
        return Icons.air_rounded;
      default:
        return Icons.medical_information_outlined;
    }
  }

  static Color _tintFor(String code, String category) {
    switch (code.toLowerCase()) {
      case 'acne':
        return const Color(0xFF3B82F6);
      case 'eczema':
        return const Color(0xFF06B6D4);
      case 'tinea':
        return const Color(0xFF10B981);
      case 'scabies':
        return const Color(0xFFF59E0B);
      case 'impetigo':
        return const Color(0xFFEF6C6C);
      case 'melasma':
        return const Color(0xFF8B5CF6);
    }
    switch (category.toLowerCase()) {
      case 'fungal':
        return const Color(0xFF10B981);
      case 'bacterial':
        return const Color(0xFFEF6C6C);
      case 'parasitic':
        return const Color(0xFFF59E0B);
      case 'viral':
        return const Color(0xFFEC4899);
      case 'pigmentation':
        return const Color(0xFF8B5CF6);
      case 'allergic':
        return const Color(0xFF0EA5E9);
      default:
        return const Color(0xFF1877F2);
    }
  }

  static Future<List<SkinCondition>> fetchConditions(String baseUrl) async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/conditions'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return kSkinConditions;
      final list = jsonDecode(utf8.decode(res.bodyBytes));
      if (list is! List || list.isEmpty) return kSkinConditions;
      return list.whereType<Map<String, dynamic>>().map((j) {
        final code = (j['code'] ?? '').toString();
        final category = (j['category'] ?? 'General').toString();
        final rawImg = (j['image_path'] ?? '').toString();
        return SkinCondition(
          conditionId: (j['condition_id'] as num?)?.toInt(),
          code: code,
          name: (j['name'] ?? '').toString(),
          category: category,
          summary: (j['description'] ?? '').toString(),
          signs: (j['common_signs'] as List? ?? [])
              .map((e) => e.toString())
              .toList(),
          icon: _iconFor(code, category),
          tint: _tintFor(code, category),
          imageAsset: rawImg.isNotEmpty
              ? rawImg
              : 'assets/images/conditions/$code.jpg',
          referenceUrl: j['reference_url'] as String?,
          referenceSource: j['reference_source'] as String?,
        );
      }).toList();
    } catch (_) {
      return kSkinConditions;
    }
  }
}
