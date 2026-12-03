import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../screens/history_page.dart';
import '../screens/result_page.dart';
import '../services/result_service.dart';

/// Feed block for the home portal: totals + the latest 3 screenings + "View all".
/// Change [refreshTick] (e.g. after a new screening) to make it reload.
class HistorySection extends StatefulWidget {
  final String baseUrl;
  final Future<String?> Function() getToken;
  final int refreshTick;

  const HistorySection({
    super.key,
    required this.baseUrl,
    required this.getToken,
    this.refreshTick = 0,
  });

  @override
  State<HistorySection> createState() => _HistorySectionState();
}

class _HistorySectionState extends State<HistorySection> {
  late final _service = ResultService(baseUrl: widget.baseUrl, getToken: widget.getToken);
  List<RecordItem> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HistorySection old) {
    super.didUpdateWidget(old);
    if (old.refreshTick != widget.refreshTick) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final r = await _service.list();
    if (!mounted) return;
    setState(() {
      _items = r.items;
      _error = r.error;
      _loading = false;
    });
  }

  Future<void> _openAll() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HistoryPage(baseUrl: widget.baseUrl, getToken: widget.getToken),
    ));
    if (mounted) _load();
  }

  void _open(RecordItem it) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ResultPage(scanId: it.scanId, baseUrl: widget.baseUrl, getToken: widget.getToken),
      ));

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _editNote(RecordItem it) async {
    final text = await askNote(context, it.note);
    if (text == null) return;
    final err = await _service.updateNote(it.scanId, text);
    if (!mounted) return;
    if (err != null) {
      _snack(err);
    } else {
      _snack('Note saved.');
      _load();
    }
  }

  Future<void> _delete(RecordItem it) async {
    if (!await confirmDelete(context)) return;
    final err = await _service.delete(it.scanId);
    if (!mounted) return;
    if (err != null) {
      _snack(err);
    } else {
      _snack('Screening deleted.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final s = HistoryStats.from(_items);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          decoration: fbCardDecoration(context, radius: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.assignment_turned_in_rounded, color: p.primary, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Recent Screening Activity',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink),
                        ),
                        Text(
                          'Your personal dermatology triage timeline',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded, size: 20)),
                  TextButton(onPressed: _openAll, child: const Text('See all', style: TextStyle(fontWeight: FontWeight.w700))),
                ],
              ),
              if (!_loading && _error == null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip(context, Icons.history_rounded, '${s.total} screenings'),
                    _chip(context, Icons.event_outlined, 'Last: ${s.lastDate}'),
                    if (s.mostCommon != null) _chip(context, Icons.biotech_outlined, 'Top: ${s.mostCommon}'),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_loading)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: fbCardDecoration(context, radius: 10),
            child: const Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: fbCardDecoration(context, radius: 10, borderColor: p.danger),
            child: Text(_error!, style: TextStyle(color: p.danger)),
          )
        else if (_items.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: fbCardDecoration(context, radius: 10),
            child: Text(
              'No screenings yet. Use the composer above to upload a skin photo and start your first check.',
              style: TextStyle(color: p.muted),
            ),
          )
        else
          for (final it in _items.take(3)) ...[
            HistoryTile(
              item: it,
              onOpen: () => _open(it),
              onEditNote: () => _editNote(it),
              onDelete: () => _delete(it),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _chip(BuildContext context, IconData i, String t) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i, size: 15, color: p.primary),
          const SizedBox(width: 6),
          Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
