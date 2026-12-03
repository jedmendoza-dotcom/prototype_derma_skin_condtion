import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/result_service.dart';
import '../widgets/app_background.dart';
import 'result_page.dart';
import 'scan_page.dart';

String formatDate(String iso) {
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${m[d.month - 1]} ${d.day}, ${d.year}';
}

/// Asks the user to type a short note for a screening. Returns the text, or null if cancelled.
Future<String?> askNote(BuildContext context, String? current) {
  final ctl = TextEditingController(text: current ?? '');
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: const Text('Patient follow-up note', style: TextStyle(fontWeight: FontWeight.w800)),
      content: TextField(
        controller: ctl,
        maxLength: 500,
        maxLines: 4,
        autofocus: true,
        decoration: const InputDecoration(
          hintText: 'For example: applied prescribed cream, redness is fading',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('Save note')),
      ],
    ),
  );
}

/// Asks for confirmation before deleting. Returns true only when the user confirms.
Future<bool> confirmDelete(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: const Text('Delete this screening?', style: TextStyle(fontWeight: FontWeight.w800)),
      content: const Text(
        'The symptom answers, photo, and screening result will be permanently deleted. This cannot be undone.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.of(ctx).danger),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Summary numbers for the dashboard cards.
class HistoryStats {
  final int total;
  final String lastDate;
  final String? mostCommon;
  const HistoryStats(this.total, this.lastDate, this.mostCommon);

  factory HistoryStats.from(List<RecordItem> items) {
    if (items.isEmpty) return const HistoryStats(0, '-', null);
    final count = <String, int>{};
    for (final i in items) {
      final c = i.topCondition;
      if (c != null) count[c] = (count[c] ?? 0) + 1;
    }
    String? best;
    count.forEach((k, v) {
      if (best == null || v > count[best]!) best = k;
    });
    return HistoryStats(items.length, formatDate(items.first.scannedAt), best);
  }
}

/// Facebook-style clinical post card for a single patient screening record.
class HistoryTile extends StatelessWidget {
  final RecordItem item;
  final VoidCallback onOpen;
  final VoidCallback? onEditNote;
  final VoidCallback? onDelete;

  const HistoryTile({
    super.key,
    required this.item,
    required this.onOpen,
    this.onEditNote,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final conf = item.topConfidence;
    final pct = conf != null ? (conf * 100).round() : null;
    final isReviewed = item.status == 'reviewed';
    final effectiveDelete = isReviewed ? null : onDelete;
    final titleCondition = (item.finalCondition ?? '').isNotEmpty
        ? item.finalCondition!
        : (item.topCondition ?? 'Screening Result');

    return Container(
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: p.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.biotech_rounded, color: p.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              titleCondition,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15.5,
                                color: p.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: isReviewed ? p.success : p.primary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatDate(item.scannedAt)} · Record #${item.scanId}'
                        '${isReviewed ? ' · Reviewed${item.reviewDecision != null ? ' (${item.reviewDecision})' : ''}' : ''}',
                        style: TextStyle(color: p.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                if (pct != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: p.primarySoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$pct% match',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: p.primary,
                      ),
                    ),
                  ),
                if (onEditNote != null || effectiveDelete != null)
                  PopupMenuButton<String>(
                    tooltip: 'More options',
                    icon: Icon(Icons.more_horiz_rounded, color: p.muted),
                    onSelected: (v) {
                      if (v == 'note') onEditNote?.call();
                      if (v == 'delete') effectiveDelete?.call();
                    },
                    itemBuilder: (_) => [
                      if (onEditNote != null)
                        PopupMenuItem(
                          value: 'note',
                          child: Row(
                            children: [
                              Icon(Icons.edit_note_rounded, size: 20, color: p.primary),
                              const SizedBox(width: 8),
                              const Text('Edit patient note'),
                            ],
                          ),
                        ),
                      if (effectiveDelete != null)
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, size: 20, color: p.danger),
                              const SizedBox(width: 8),
                              Text('Delete record', style: TextStyle(color: p.danger)),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.ink,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  if ((item.note ?? '').isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: p.bg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.sticky_note_2_outlined, size: 16, color: p.accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'My follow-up note',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: p.muted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(item.note!, style: const TextStyle(fontSize: 13)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: _PostAction(
                    icon: Icons.assignment_turned_in_outlined,
                    label: 'View report',
                    color: p.primary,
                    onTap: onOpen,
                  ),
                ),
                if (onEditNote != null)
                  Expanded(
                    child: _PostAction(
                      icon: Icons.edit_note_rounded,
                      label: (item.note ?? '').isEmpty ? 'Add note' : 'Edit note',
                      color: p.muted,
                      onTap: onEditNote!,
                    ),
                  ),
                if (effectiveDelete != null)
                  Expanded(
                    child: _PostAction(
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      color: p.danger,
                      onTap: effectiveDelete,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PostAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _PostAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Patient Records Timeline: summary stats + every past screening (newest first).
class HistoryPage extends StatefulWidget {
  final String baseUrl;
  final Future<String?> Function() getToken;
  const HistoryPage({super.key, required this.baseUrl, required this.getToken});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late final _service = ResultService(baseUrl: widget.baseUrl, getToken: widget.getToken);
  List<RecordItem> _items = [];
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
    final r = await _service.list();
    if (!mounted) return;
    setState(() {
      _items = r.items;
      _error = r.error;
      _loading = false;
    });
  }

  void _open(RecordItem it) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ResultPage(scanId: it.scanId, baseUrl: widget.baseUrl, getToken: widget.getToken),
      ));

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _create() async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ScanPage(baseUrl: widget.baseUrl, getToken: widget.getToken),
    ));
    if (mounted) _load();
  }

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

  Widget _stat(IconData icon, String value, String label) {
    final p = AppColors.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: fbCardDecoration(context, radius: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: p.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: p.primary, size: 18),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: p.muted, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final s = HistoryStats.from(_items);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        title: const Text('My Screening Records', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _create,
              icon: const Icon(Icons.add_a_photo_rounded, size: 18),
              label: const Text('New scan'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
            ),
          ),
        ],
      ),
      body: AppBackground(
        asset: 'assets/images/bg_dashboard.png',
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('Try again')),
                      ],
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 700),
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Row(
                            children: [
                              _stat(Icons.history_rounded, '${s.total}', 'Screenings'),
                              const SizedBox(width: 10),
                              _stat(Icons.event_outlined, s.lastDate, 'Last screening'),
                              const SizedBox(width: 10),
                              _stat(Icons.biotech_outlined, s.mostCommon ?? '-', 'Most common'),
                            ],
                          ),
                          const SizedBox(height: 16),
                          if (_items.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(32),
                              decoration: fbCardDecoration(context, radius: 10),
                              child: Column(
                                children: [
                                  Icon(Icons.folder_open_rounded, size: 44, color: p.muted),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'No screening records yet',
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Start a skin screening to save your photo check and clinical guidance here.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: p.muted),
                                  ),
                                  const SizedBox(height: 14),
                                  FilledButton.icon(
                                    onPressed: _create,
                                    icon: const Icon(Icons.add_a_photo_rounded, size: 18),
                                    label: const Text('Start screening'),
                                  ),
                                ],
                              ),
                            )
                          else
                            for (final it in _items) ...[
                              HistoryTile(
                                item: it,
                                onOpen: () => _open(it),
                                onEditNote: () => _editNote(it),
                                onDelete: () => _delete(it),
                              ),
                              const SizedBox(height: 12),
                            ],
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 16),
                            child: Text(
                              'Screening results are for informational triage and are not a medical diagnosis.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
