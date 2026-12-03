import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/scan_options.dart';
import '../data/skin_conditions.dart';
import '../services/condition_service.dart';
import '../services/review_service.dart';
import '../widgets/app_background.dart';
import 'history_page.dart';

/// De-identified clinical review workspace for medical reviewers.
/// Patient identities are withheld by PostgreSQL RLS; clinicians see only
/// intake details, screening photos, and AI/rule predictions.
class ReviewerPage extends StatefulWidget {
  final String baseUrl;
  final Future<String?> Function() getToken;

  const ReviewerPage({
    super.key,
    required this.baseUrl,
    required this.getToken,
  });

  @override
  State<ReviewerPage> createState() => _ReviewerPageState();
}

class _ReviewerPageState extends State<ReviewerPage> {
  late final ReviewService _service =
      ReviewService(baseUrl: widget.baseUrl, getToken: widget.getToken);

  String _filter = 'pending';
  List<ReviewQueueItem> _queue = [];
  List<SkinCondition> _catalog = kSkinConditions;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.fetchQueue(status: _filter),
        ConditionService.fetchConditions(widget.baseUrl),
      ]);
      if (!mounted) return;
      setState(() {
        _queue = results[0] as List<ReviewQueueItem>;
        _catalog = results[1] as List<SkinCondition>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  String _choiceLabel(List<ChoiceOption> opts, String? code) {
    if (code == null || code.isEmpty) return '-';
    for (final o in opts) {
      if (o.code == code) return o.label;
    }
    return code;
  }

  Future<void> _openCase(ReviewQueueItem item) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CaseReviewDialog(
        scanId: item.scanId,
        service: _service,
        catalog: _catalog,
        choiceLabel: _choiceLabel,
      ),
    );
    if (saved == true && mounted) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        title: const Text(
          'Medical Reviewer Queue',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh queue',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: AppBackground(
        asset: 'assets/images/bg_dashboard.png',
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Container(
                      margin: const EdgeInsets.all(24),
                      padding: const EdgeInsets.all(24),
                      constraints: const BoxConstraints(maxWidth: 420),
                      decoration: fbCardDecoration(context, radius: 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.rate_review_outlined, size: 42, color: p.danger),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 14),
                          FilledButton(onPressed: _load, child: const Text('Try again')),
                        ],
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: fbCardDecoration(context, radius: 10),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Icon(Icons.privacy_tip_outlined, color: p.primary, size: 20),
                                const Text(
                                  'De-identified Cases:',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                for (final f in [
                                  ('pending', 'Pending'),
                                  ('reviewed', 'Reviewed'),
                                  ('all', 'All'),
                                ])
                                  ChoiceChip(
                                    label: Text(f.$2),
                                    selected: _filter == f.$1,
                                    onSelected: (_) {
                                      setState(() => _filter = f.$1);
                                      _load();
                                    },
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_queue.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(32),
                              decoration: fbCardDecoration(context, radius: 10),
                              child: Column(
                                children: [
                                  Icon(Icons.check_circle_outline_rounded, size: 42, color: p.success),
                                  const SizedBox(height: 10),
                                  Text(
                                    _filter == 'pending'
                                        ? 'All screening cases have been reviewed'
                                        : 'No screening cases found',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                                ],
                              ),
                            )
                          else
                            for (final item in _queue) ...[
                              _QueueCard(
                                item: item,
                                bodyAreaLabel: _choiceLabel(kBodyAreas, item.bodyArea),
                                onReview: () => _openCase(item),
                              ),
                              const SizedBox(height: 10),
                            ],
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}

class _QueueCard extends StatelessWidget {
  final ReviewQueueItem item;
  final String bodyAreaLabel;
  final VoidCallback onReview;

  const _QueueCard({
    required this.item,
    required this.bodyAreaLabel,
    required this.onReview,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final reviewed = item.status == 'reviewed';
    final pct = item.topConfidence != null ? (item.topConfidence! * 100).round() : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: reviewed ? fade(p.success, 0.14) : p.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              reviewed ? Icons.verified_rounded : Icons.biotech_rounded,
              color: reviewed ? p.success : p.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Case #${item.scanId}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: reviewed ? fade(p.success, 0.14) : p.warningBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        reviewed
                            ? 'Reviewed (${item.reviewDecision ?? 'saved'})'
                            : 'Pending review',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: reviewed ? p.success : p.warning,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Top AI match: ${item.finalCondition ?? item.topCondition ?? 'Pending'}'
                  '${pct != null ? ' ($pct%)' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
                const SizedBox(height: 3),
                Text(
                  '${formatDate(item.scannedAt)} · Age: ${item.ageGroup ?? '-'} · '
                  'Area: $bodyAreaLabel · Itch: ${item.itchScore ?? 0}/10',
                  style: TextStyle(color: p.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onReview,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
            child: Text(reviewed ? 'Inspect' : 'Review'),
          ),
        ],
      ),
    );
  }
}

class _CaseReviewDialog extends StatefulWidget {
  final int scanId;
  final ReviewService service;
  final List<SkinCondition> catalog;
  final String Function(List<ChoiceOption>, String?) choiceLabel;

  const _CaseReviewDialog({
    required this.scanId,
    required this.service,
    required this.catalog,
    required this.choiceLabel,
  });

  @override
  State<_CaseReviewDialog> createState() => _CaseReviewDialogState();
}

class _CaseReviewDialogState extends State<_CaseReviewDialog> {
  ReviewCaseDetail? _detail;
  Uint8List? _imageBytes;
  String? _error;
  bool _loading = true;
  bool _submitting = false;

  String _decision = 'confirmed';
  int? _selectedConditionId;
  final _comments = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comments.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.service.fetchCase(widget.scanId),
        widget.service.fetchImageBytes(widget.scanId),
      ]);
      if (!mounted) return;
      final d = results[0] as ReviewCaseDetail;
      final img = results[1] as Uint8List?;
      setState(() {
        _detail = d;
        _imageBytes = img;
        _decision = d.review?.decision ?? 'confirmed';
        _selectedConditionId = d.review?.finalConditionId ??
            (d.predictions.isNotEmpty
                ? d.predictions.first.conditionId
                : widget.catalog.where((c) => c.conditionId != null).firstOrNull?.conditionId);
        _comments.text = d.review?.comments ?? '';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await widget.service.submitReview(
        scanId: widget.scanId,
        decision: _decision,
        finalConditionId: _decision == 'rejected' ? null : _selectedConditionId,
        comments: _comments.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final selectable = widget.catalog.where((c) => c.conditionId != null).toList();
    final d = _detail;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(
        'Clinical Review · Case #${widget.scanId}',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 560,
        child: _loading
            ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()))
            : _error != null
                ? Text(_error!)
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_imageBytes != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 240),
                              child: Image.memory(_imageBytes!, fit: BoxFit.contain),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: p.bg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: p.line),
                            ),
                            child: Text(
                              'No screening photo uploaded or description-only intake.',
                              style: TextStyle(color: p.muted, fontSize: 13),
                            ),
                          ),
                        const SizedBox(height: 12),
                        Text(
                          'Intake Summary',
                          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Age: ${widget.choiceLabel(kAgeGroups, d!.ageGroup)} · '
                          'Duration: ${widget.choiceLabel(kDurations, d.durationRange)} · '
                          'Area: ${widget.choiceLabel(kBodyAreas, d.bodyArea)}\n'
                          'Itch: ${d.itchScore}/10 · Swelling: ${d.hasSwelling ? 'Yes' : 'No'} · '
                          'Allergies: ${d.hasAllergy ? (d.allergyDetails ?? 'Yes') : 'No'}',
                          style: TextStyle(fontSize: 13, color: p.muted, height: 1.45),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: p.bg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: p.line),
                          ),
                          child: Text(d.description, style: const TextStyle(fontSize: 13.5, height: 1.4)),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'AI & Rules Screening Predictions',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        for (final pred in d.predictions)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '#${pred.rank} ${pred.name} (${(pred.confidence * 100).round()}%)',
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          ),
                        const Divider(height: 22),
                        const Text(
                          'Clinician Decision',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final opt in [
                              ('confirmed', 'Confirm Top Match'),
                              ('corrected', 'Correct Condition'),
                              ('rejected', 'Reject / Retake'),
                            ])
                              ChoiceChip(
                                label: Text(opt.$2),
                                selected: _decision == opt.$1,
                                onSelected: (_) => setState(() => _decision = opt.$1),
                              ),
                          ],
                        ),
                        if (_decision != 'rejected') ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            initialValue: selectable.any((c) => c.conditionId == _selectedConditionId)
                                ? _selectedConditionId
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'Final clinical condition',
                            ),
                            isExpanded: true,
                            items: selectable
                                .map((c) => DropdownMenuItem<int>(
                                      value: c.conditionId!,
                                      child: Text('${c.name} (${c.category})'),
                                    ))
                                .toList(),
                            onChanged: (v) => setState(() => _selectedConditionId = v),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextField(
                          controller: _comments,
                          maxLines: 3,
                          maxLength: 1000,
                          decoration: const InputDecoration(
                            labelText: 'Clinician notes (shown to patient)',
                            hintText: 'Add clinical observations or follow-up recommendations',
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: (_loading || _error != null || _submitting) ? null : _submit,
          child: Text(_submitting ? 'Saving...' : 'Submit review'),
        ),
      ],
    );
  }
}
