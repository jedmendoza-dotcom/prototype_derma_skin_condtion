import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme.dart';
import '../data/scan_options.dart';
import '../services/result_service.dart';
import '../widgets/app_background.dart';

/// Shows the clinical screening report: the most likely conditions, short descriptions,
/// matched signs, when to see a doctor, and a "More details" link to a trusted medical page.
class ResultPage extends StatefulWidget {
  final int scanId;
  final String baseUrl;
  final Future<String?> Function() getToken;
  const ResultPage({super.key, required this.scanId, required this.baseUrl, required this.getToken});

  @override
  State<ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<ResultPage> {
  late final _service = ResultService(baseUrl: widget.baseUrl, getToken: widget.getToken);
  ScreeningResult? _r;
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
    final f = await _service.fetch(widget.scanId);
    if (!mounted) return;
    setState(() {
      _r = f.result;
      _error = f.error;
      _loading = false;
    });
  }

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open the link.')));
    }
  }

  Widget _card(Widget child, {Color? border, Color? fill}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: fbCardDecoration(context, color: fill, borderColor: border, radius: 10),
        child: child,
      );

  String _level(double c) => c >= 0.6 ? 'Strong match' : (c >= 0.4 ? 'Possible match' : 'Weak match');

  Widget _condition(ConditionResult c, {required bool top}) {
    final p = AppColors.of(context);
    final g = c.guidance;
    final pct = (c.confidence * 100).round();
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: top ? p.primarySoft : p.bg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  top ? Icons.biotech_rounded : Icons.medical_information_outlined,
                  color: top ? p.primary : p.muted,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      style: TextStyle(
                        fontSize: top ? 18.5 : 16,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    Text(c.category, style: TextStyle(color: p.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$pct% · ${_level(c.confidence)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: c.confidence.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: p.bg,
              color: top ? p.primary : p.accent,
            ),
          ),
          const SizedBox(height: 12),
          Text(c.description, style: const TextStyle(height: 1.5, fontSize: 14)),
          if (c.commonSigns.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              c.matchedSigns.isEmpty
                  ? 'Typical signs'
                  : 'Typical signs (green = matches your symptom description)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.muted),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: c.commonSigns.map((s) {
                final hit = c.matchedSigns.contains(s);
                return Chip(
                  avatar: hit ? Icon(Icons.check_circle, size: 16, color: p.success) : null,
                  label: Text(s, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: hit ? fade(p.success, 0.14) : p.bg,
                  side: BorderSide(color: hit ? fade(p.success, 0.4) : p.line),
                );
              }).toList(),
            ),
          ],
          if (top && g != null) ...[
            const Divider(height: 24),
            if ((g.advice ?? '').isNotEmpty) ...[
              Row(
                children: [
                  Icon(Icons.healing_outlined, size: 17, color: p.primary),
                  const SizedBox(width: 6),
                  const Text('Recommended next steps', style: TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 6),
              Text(g.advice!, style: const TextStyle(height: 1.5, fontSize: 14)),
            ],
            if ((g.seeDoctorWhen ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.local_hospital_outlined, size: 17, color: p.danger),
                  const SizedBox(width: 6),
                  const Text('Consult a physician if', style: TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
              const SizedBox(height: 6),
              Text(g.seeDoctorWhen!, style: const TextStyle(height: 1.5, fontSize: 14)),
            ],
          ],
          if (c.moreDetailsUrl != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _open(c.moreDetailsUrl!),
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
              label: Text('Medical reference${c.moreDetailsSource != null ? ' (${c.moreDetailsSource})' : ''}'),
            ),
          ],
        ],
      ),
      border: top ? p.primary : null,
    );
  }

  String _label(List<ChoiceOption> options, String code) {
    for (final o in options) {
      if (o.code == code) return o.label;
    }
    return code;
  }

  Widget _answersCard(YourAnswers a) {
    final p = AppColors.of(context);
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 112,
                child: Text(k, style: TextStyle(color: p.muted, fontWeight: FontWeight.w600, fontSize: 13.5)),
              ),
              Expanded(child: Text(v, style: const TextStyle(fontSize: 13.5))),
            ],
          ),
        );
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, size: 18, color: p.primary),
              const SizedBox(width: 8),
              const Text('Patient Intake Summary', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ],
          ),
          const Divider(height: 18),
          row('Age group', _label(kAgeGroups, a.ageGroup)),
          row('Duration', _label(kDurations, a.durationRange)),
          if ((a.bodyArea ?? '').isNotEmpty) row('Body area', _label(kBodyAreas, a.bodyArea!)),
          row('Itch severity', a.itchScore == 0 ? 'None' : '${a.itchScore} / 10'),
          row('Swelling', a.hasSwelling ? 'Yes' : 'No'),
          row('Allergies', a.hasAllergy ? (a.allergyDetails ?? 'Yes') : 'No'),
          row('Description', a.description),
        ],
      ),
    );
  }

  Widget _reviewCard(MedicalReviewSummary rev) {
    final p = AppColors.of(context);
    final isConfirmed = rev.decision == 'confirmed';
    final isCorrected = rev.decision == 'corrected';
    final badgeColor = isConfirmed
        ? p.success
        : (isCorrected ? p.primary : p.danger);
    final label = isConfirmed
        ? 'Confirmed by Clinician'
        : (isCorrected ? 'Updated by Clinician' : 'Rejected / Retake Recommended');
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_rounded, size: 19, color: badgeColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Medical Reviewer Assessment',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: p.ink),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: fade(badgeColor, 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  label,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: badgeColor),
                ),
              ),
            ],
          ),
          const Divider(height: 18),
          if ((rev.finalConditionName ?? '').isNotEmpty) ...[
            Text(
              'Clinician Impression: ${rev.finalConditionName}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 6),
          ],
          if ((rev.comments ?? '').isNotEmpty)
            Text(rev.comments!, style: const TextStyle(height: 1.5, fontSize: 13.5))
          else
            Text(
              'Reviewed without additional clinical notes.',
              style: TextStyle(color: p.muted, fontSize: 13.5),
            ),
        ],
      ),
      border: badgeColor,
    );
  }

  Widget _body(ScreeningResult r) {
    final p = AppColors.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _card(
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: p.primarySoft, shape: BoxShape.circle),
                    child: Icon(Icons.local_hospital_rounded, color: p.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dermatology Screening Report #${r.scanId}',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          r.basis == 'description_only'
                              ? 'Basis: Symptom intake only'
                              : 'Basis: Skin photo + symptom intake',
                          style: TextStyle(color: p.muted, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: r.medicalReview != null ? fade(p.success, 0.14) : p.bg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: r.medicalReview != null ? fade(p.success, 0.35) : p.line,
                      ),
                    ),
                    child: Text(
                      r.medicalReview != null ? 'Reviewed' : 'Pending Review',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: r.medicalReview != null ? p.success : p.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (r.medicalReview != null) _reviewCard(r.medicalReview!),
            _card(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, color: p.warning),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r.disclaimer, style: const TextStyle(height: 1.5, fontSize: 13.5))),
                ],
              ),
              fill: p.warningBg,
              border: p.warning,
            ),
            if (r.answers != null) _answersCard(r.answers!),
            for (final n in r.notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(n, style: TextStyle(color: p.muted, height: 1.4, fontSize: 13)),
              ),
            if (r.inconclusive)
              _card(
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No clear match', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    SizedBox(height: 6),
                    Text(
                      'We could not match your answers and photo to one condition with enough certainty. '
                      'The conditions below are only possibilities. Please consult a doctor or clinic.',
                      style: TextStyle(height: 1.5),
                    ),
                  ],
                ),
                border: p.danger,
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 8, left: 2),
                child: Text(
                  'MOST LIKELY CONDITION',
                  style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                ),
              ),
            for (var i = 0; i < r.conditions.length; i++) ...[
              if (i == 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, top: 4, left: 2),
                  child: Text(
                    'OTHER POSSIBILITIES',
                    style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                  ),
                ),
              _condition(r.conditions[i], top: i == 0 && !r.inconclusive),
            ],
            _card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.emergency_outlined, color: p.danger, size: 20),
                      const SizedBox(width: 8),
                      const Text('Seek urgent medical care if', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final f in r.redFlags)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('•  ', style: TextStyle(color: p.danger, fontWeight: FontWeight.w800)),
                          Expanded(child: Text(f, style: const TextStyle(height: 1.4, fontSize: 13.5))),
                        ],
                      ),
                    ),
                ],
              ),
              border: p.danger,
            ),
            const SizedBox(height: 4),
            Text(
              'Reference no. ${r.scanId}',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(title: const Text('Clinical Screening Result', style: TextStyle(fontWeight: FontWeight.w800))),
      body: AppBackground(
        asset: 'assets/images/bg_screening.png',
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton(onPressed: _load, child: const Text('Try again')),
                        ],
                      ),
                    ),
                  )
                : _body(_r!),
      ),
    );
  }
}
