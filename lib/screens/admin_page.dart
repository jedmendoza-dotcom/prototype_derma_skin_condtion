import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/validators.dart';
import '../services/admin_service.dart';
import '../widgets/app_background.dart';
import 'history_page.dart';

/// Administrator Dashboard displaying system metrics, condition analytics,
/// user/staff account management, scans, ML model versions, monthly statistics,
/// and security logs over the dashboard illustration.
class AdminPage extends StatefulWidget {
  final String baseUrl;
  final Future<String?> Function() getToken;
  final String currentUsername;

  const AdminPage({
    super.key,
    required this.baseUrl,
    required this.getToken,
    required this.currentUsername,
  });

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  late final AdminService _service =
      AdminService(baseUrl: widget.baseUrl, getToken: widget.getToken);

  AdminOverview? _data;
  List<AdminScanItem> _scans = [];
  List<AdminModelItem> _models = [];
  List<AdminLoginAttempt> _attempts = [];
  List<AdminConditionItem> _conditions = [];
  AdminReportsBundle? _reports;

  String _section = 'overview'; // overview | users | scans | conditions | reports
  String? _error;
  bool _loading = true;
  int? _togglingUserId;
  int? _activatingModelId;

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
      final overview = await _service.fetchOverview();
      List<AdminScanItem> scans = [];
      List<AdminModelItem> models = [];
      List<AdminLoginAttempt> attempts = [];
      List<AdminConditionItem> conditions = [];
      AdminReportsBundle? reports;
      try {
        final extra = await Future.wait([
          _service.fetchScans(),
          _service.fetchModels(),
          _service.fetchLoginAttempts(),
          _service.fetchReports(),
          _service.fetchConditions(),
        ]);
        scans = extra[0] as List<AdminScanItem>;
        models = extra[1] as List<AdminModelItem>;
        attempts = extra[2] as List<AdminLoginAttempt>;
        reports = extra[3] as AdminReportsBundle;
        conditions = extra[4] as List<AdminConditionItem>;
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _data = overview;
        _scans = scans;
        _models = models;
        _attempts = attempts;
        _conditions = conditions;
        _reports = reports;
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

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _toggleUser(AdminUserItem u) async {
    setState(() => _togglingUserId = u.userId);
    try {
      await _service.setUserActive(u.userId, !u.isActive);
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _togglingUserId = null);
    }
  }

  Future<void> _changeRole(AdminUserItem u, String nextRole) async {
    if (nextRole == u.role) return;
    setState(() => _togglingUserId = u.userId);
    try {
      await _service.setUserRole(u.userId, nextRole);
      _snack('Updated @${u.username} to $nextRole.');
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _togglingUserId = null);
    }
  }

  Future<void> _deleteUser(AdminUserItem u) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Delete User Account', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          'Permanently delete @${u.username} (${u.firstName} ${u.lastName}) and all of their screenings?\n\n'
          'This cannot be undone. If you only want to block sign-in while keeping records, cancel and turn off the active switch instead.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.of(ctx).danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _togglingUserId = u.userId);
    try {
      await _service.deleteUser(u.userId);
      _snack('Deleted @${u.username}.');
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _togglingUserId = null);
    }
  }

  Future<void> _activateModel(AdminModelItem m) async {
    setState(() => _activatingModelId = m.modelId);
    try {
      await _service.activateModel(m.modelId);
      _snack('Activated ${m.name} v${m.version}.');
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _activatingModelId = null);
    }
  }

  Future<void> _openCreateStaffDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateStaffDialog(service: _service),
    );
    if (created == true && mounted) {
      _snack('Account created.');
      _load();
    }
  }

  Future<void> _openConditionDialog([AdminConditionItem? existing]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _ConditionUpsertDialog(service: _service, existing: existing),
    );
    if (saved == true && mounted) {
      _snack(existing == null ? 'Condition added to catalog.' : 'Condition updated.');
      _load();
    }
  }

  Widget _statCard(IconData icon, Color color, String value, String label) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: fbCardDecoration(context, radius: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: fade(color, .14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final data = _data;

    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        title: const Text('Admin Clinical Dashboard', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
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
                          Icon(Icons.admin_panel_settings_outlined, size: 42, color: p.danger),
                          const SizedBox(height: 10),
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 14),
                          FilledButton(onPressed: _load, child: const Text('Try again')),
                        ],
                      ),
                    ),
                  )
                : Builder(
                    builder: (context) {
                      final overview = data!;
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 940),
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: fbCardDecoration(context, radius: 10),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    for (final s in [
                                      ('overview', 'Overview', Icons.dashboard_outlined),
                                      ('users', 'Users & Staff', Icons.manage_accounts_rounded),
                                      ('scans', 'Scans & Models', Icons.document_scanner_rounded),
                                      ('conditions', 'Conditions', Icons.medical_information_rounded),
                                      ('reports', 'Reports & Security', Icons.analytics_outlined),
                                    ])
                                      Semantics(
                                        button: true,
                                        selected: _section == s.$1,
                                        label: '${s.$2} dashboard section',
                                        child: ChoiceChip(
                                          avatar: Icon(s.$3, size: 17),
                                          label: Text(s.$2),
                                          selected: _section == s.$1,
                                          onSelected: (_) => setState(() => _section = s.$1),
                                        ),
                                      ),
                                    const Spacer(),
                                    Semantics(
                                      button: true,
                                      label: 'Create staff or patient account',
                                      child: FilledButton.icon(
                                        onPressed: _openCreateStaffDialog,
                                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                                        label: const Text('Create Staff'),
                                        style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              if (_section == 'overview') ...[
                                LayoutBuilder(
                                  builder: (context, c) {
                                    final cols = c.maxWidth >= 700 ? 4 : 2;
                                    const spacing = 10.0;
                                    final itemWidth = (c.maxWidth - spacing * (cols - 1)) / cols;
                                    return Wrap(
                                      spacing: spacing,
                                      runSpacing: spacing,
                                      children: [
                                        SizedBox(
                                          width: itemWidth,
                                          child: _statCard(
                                            Icons.people_alt_rounded,
                                            p.primary,
                                            '${overview.stats.totalUsers}',
                                            'Total accounts',
                                          ),
                                        ),
                                        SizedBox(
                                          width: itemWidth,
                                          child: _statCard(
                                            Icons.verified_user_rounded,
                                            p.success,
                                            '${overview.stats.activeUsers}',
                                            'Active accounts',
                                          ),
                                        ),
                                        SizedBox(
                                          width: itemWidth,
                                          child: _statCard(
                                            Icons.document_scanner_rounded,
                                            p.accent,
                                            '${overview.stats.totalScans}',
                                            'Total screenings',
                                          ),
                                        ),
                                        SizedBox(
                                          width: itemWidth,
                                          child: _statCard(
                                            Icons.trending_up_rounded,
                                            const Color(0xFF7B6EF6),
                                            '${overview.stats.recentScans7d}',
                                            'Last 7 days',
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 14),
                                if (overview.conditions.isNotEmpty) ...[
                                  _ConditionBreakdownCard(conditions: overview.conditions),
                                  const SizedBox(height: 14),
                                ],
                                _UsersCard(
                                  users: overview.users,
                                  currentUsername: widget.currentUsername,
                                  togglingUserId: _togglingUserId,
                                  onToggleActive: _toggleUser,
                                  onChangeRole: _changeRole,
                                  onDeleteUser: _deleteUser,
                                ),
                                const SizedBox(height: 14),
                                _AuditCard(logs: overview.auditLogs),
                              ] else if (_section == 'users') ...[
                                _UsersCard(
                                  users: overview.users,
                                  currentUsername: widget.currentUsername,
                                  togglingUserId: _togglingUserId,
                                  onToggleActive: _toggleUser,
                                  onChangeRole: _changeRole,
                                  onDeleteUser: _deleteUser,
                                ),
                              ] else if (_section == 'scans') ...[
                                _ModelsCard(
                                  models: _models,
                                  activatingModelId: _activatingModelId,
                                  onActivate: _activateModel,
                                ),
                                const SizedBox(height: 14),
                                _ScansCard(scans: _scans),
                              ] else if (_section == 'conditions') ...[
                                _ConditionsCard(
                                  conditions: _conditions,
                                  onAdd: () => _openConditionDialog(),
                                  onEdit: (item) => _openConditionDialog(item),
                                ),
                              ] else ...[
                                _ReportsCard(reports: _reports),
                                const SizedBox(height: 14),
                                _LoginAttemptsCard(attempts: _attempts),
                                const SizedBox(height: 14),
                                _AuditCard(logs: overview.auditLogs),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

class _ConditionBreakdownCard extends StatelessWidget {
  final List<AdminConditionCount> conditions;
  const _ConditionBreakdownCard({required this.conditions});

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final maxCount = conditions.fold<int>(1, (m, e) => e.count > m ? e.count : m);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bar_chart_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Top Screening Predictions',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final item in conditions) ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    item.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: item.count / maxCount,
                      minHeight: 8,
                      backgroundColor: p.bg,
                      color: p.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 32,
                  child: Text(
                    '${item.count}',
                    textAlign: TextAlign.right,
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _UsersCard extends StatelessWidget {
  final List<AdminUserItem> users;
  final String currentUsername;
  final int? togglingUserId;
  final ValueChanged<AdminUserItem> onToggleActive;
  final void Function(AdminUserItem, String) onChangeRole;
  final ValueChanged<AdminUserItem> onDeleteUser;

  const _UsersCard({
    required this.users,
    required this.currentUsername,
    required this.togglingUserId,
    required this.onToggleActive,
    required this.onChangeRole,
    required this.onDeleteUser,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.manage_accounts_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Registered Accounts',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < users.length; i++) ...[
            if (i > 0) const Divider(height: 14),
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: p.primarySoft,
                  child: Text(
                    users[i].username.isEmpty ? '?' : users[i].username[0].toUpperCase(),
                    style: TextStyle(color: p.primary, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${users[i].firstName} ${users[i].lastName} (@${users[i].username})',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      Text(
                        'Role: ${users[i].role} · ${users[i].authProvider}',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ],
                  ),
                ),
                if (users[i].username == currentUsername)
                  const Chip(
                    label: Text('You'),
                    visualDensity: VisualDensity.compact,
                  )
                else ...[
                  DropdownButton<String>(
                    value: ['patient', 'medical_reviewer', 'administrator']
                            .contains(users[i].role)
                        ? users[i].role
                        : 'patient',
                    underline: const SizedBox.shrink(),
                    style: TextStyle(fontSize: 12.5, color: p.ink, fontWeight: FontWeight.w600),
                    items: const [
                      DropdownMenuItem(value: 'patient', child: Text('patient')),
                      DropdownMenuItem(value: 'medical_reviewer', child: Text('medical_reviewer')),
                      DropdownMenuItem(value: 'administrator', child: Text('administrator')),
                    ],
                    onChanged: togglingUserId == users[i].userId
                        ? null
                        : (v) {
                            if (v != null) onChangeRole(users[i], v);
                          },
                  ),
                  const SizedBox(width: 4),
                  Switch(
                    value: users[i].isActive,
                    onChanged: togglingUserId == users[i].userId
                        ? null
                        : (_) => onToggleActive(users[i]),
                  ),
                  Semantics(
                    button: true,
                    label: 'Delete account ${users[i].username}',
                    child: IconButton(
                      tooltip: 'Delete account',
                      icon: Icon(Icons.delete_outline_rounded, color: p.danger, size: 20),
                      onPressed: togglingUserId == users[i].userId
                          ? null
                          : () => onDeleteUser(users[i]),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ModelsCard extends StatelessWidget {
  final List<AdminModelItem> models;
  final int? activatingModelId;
  final ValueChanged<AdminModelItem> onActivate;

  const _ModelsCard({
    required this.models,
    required this.activatingModelId,
    required this.onActivate,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.memory_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Registered ML Models',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (models.isEmpty)
            Text('No models registered.', style: TextStyle(color: p.muted))
          else
            for (var i = 0; i < models.length; i++) ...[
              if (i > 0) const Divider(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${models[i].name} · v${models[i].version}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        Text(
                          '${models[i].trainingData ?? 'Clinical dataset'}'
                          '${models[i].accuracy != null ? ' · Accuracy: ${(models[i].accuracy! * 100).toStringAsFixed(1)}%' : ''}',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  if (models[i].isActive)
                    Chip(
                      label: const Text('Active'),
                      backgroundColor: fade(p.success, 0.14),
                      labelStyle: TextStyle(color: p.success, fontWeight: FontWeight.w700),
                      visualDensity: VisualDensity.compact,
                    )
                  else
                    OutlinedButton(
                      onPressed: activatingModelId == models[i].modelId
                          ? null
                          : () => onActivate(models[i]),
                      child: const Text('Activate'),
                    ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

class _ScansCard extends StatelessWidget {
  final List<AdminScanItem> scans;
  const _ScansCard({required this.scans});

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.document_scanner_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Recent Screenings',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (scans.isEmpty)
            Text('No screenings recorded yet.', style: TextStyle(color: p.muted))
          else
            for (var i = 0; i < scans.length; i++) ...[
              if (i > 0) const Divider(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Scan #${scans[i].scanId} · @${scans[i].username ?? 'patient'}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        Text(
                          '${scans[i].finalCondition ?? scans[i].topCondition ?? 'Pending'} · '
                          'Status: ${scans[i].status}'
                          '${scans[i].reviewDecision != null ? ' (${scans[i].reviewDecision})' : ''}',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    formatDate(scans[i].scannedAt),
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

class _ReportsCard extends StatelessWidget {
  final AdminReportsBundle? reports;
  const _ReportsCard({required this.reports});

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final items = reports?.items ?? const [];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Monthly Condition Statistics (v_condition_stats)',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
              ),
              if (reports != null)
                Chip(
                  label: Text('DB role: ${reports!.dbRole}'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Text('No statistical rows recorded yet.', style: TextStyle(color: p.muted))
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      items[i].condition,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                  ),
                  Text(
                    '${formatDate(items[i].month)} · ${items[i].predictions} scans · '
                    '${(items[i].avgConfidence * 100).toStringAsFixed(0)}% avg',
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

class _LoginAttemptsCard extends StatelessWidget {
  final List<AdminLoginAttempt> attempts;
  const _LoginAttemptsCard({required this.attempts});

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.login_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Recent Sign-In Attempts',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (attempts.isEmpty)
            Text('No login attempts recorded yet.', style: TextStyle(color: p.muted))
          else
            for (var i = 0; i < attempts.length; i++) ...[
              if (i > 0) const Divider(height: 12),
              Row(
                children: [
                  Icon(
                    attempts[i].wasSuccessful ? Icons.check_circle_rounded : Icons.cancel_rounded,
                    size: 16,
                    color: attempts[i].wasSuccessful ? p.success : p.danger,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${attempts[i].usernameTried} (${attempts[i].ipAddress ?? 'local'})',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  Text(
                    formatDate(attempts[i].attemptedAt),
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

class _AuditCard extends StatelessWidget {
  final List<AdminAuditItem> logs;
  const _AuditCard({required this.logs});

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.security_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Recent Security & Activity Logs',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (logs.isEmpty)
            Text('No audit events recorded yet.', style: TextStyle(color: p.muted))
          else
            for (var i = 0; i < logs.length; i++) ...[
              if (i > 0) const Divider(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${logs[i].username} · ${logs[i].action}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  Text(
                    formatDate(logs[i].createdAt),
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

class _CreateStaffDialog extends StatefulWidget {
  final AdminService service;
  const _CreateStaffDialog({required this.service});

  @override
  State<_CreateStaffDialog> createState() => _CreateStaffDialogState();
}

class _CreateStaffDialogState extends State<_CreateStaffDialog> {
  final _key = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _middle = TextEditingController();
  final _contact = TextEditingController();
  final _age = TextEditingController(text: '30');
  final _email = TextEditingController();
  final _user = TextEditingController();
  final _pw = TextEditingController();
  final _otp = TextEditingController();
  String _role = 'medical_reviewer';
  bool _saving = false;
  bool _otpStep = false;
  String? _maskedEmail;
  String? _devCode;
  String? _info;
  String? _error;
  int _cooldown = 0;
  int _resendsLeft = 3;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _first.dispose();
    _last.dispose();
    _middle.dispose();
    _contact.dispose();
    _age.dispose();
    _email.dispose();
    _user.dispose();
    _pw.dispose();
    _otp.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _timer?.cancel();
    setState(() => _cooldown = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldown <= 1) {
        t.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown--);
      }
    });
  }

  Future<void> _requestOtp() async {
    if (!(_key.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final res = await widget.service.requestStaffOtp(
      email: _email.text.trim().toLowerCase(),
      firstName: _first.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (res.ok) {
        _otpStep = true;
        _maskedEmail = res.maskedEmail ?? _email.text.trim();
        _resendsLeft = res.resendsLeft;
        _devCode = res.devCode;
        _info = 'Enter the 6-digit verification code sent to $_maskedEmail.';
      } else {
        _error = res.message;
      }
    });
    if (res.ok) _startCooldown(res.cooldownSeconds);
  }

  Future<void> _resendOtp() async {
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });
    final res = await widget.service.requestStaffOtp(
      email: _email.text.trim().toLowerCase(),
      firstName: _first.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (res.ok) {
        _resendsLeft = res.resendsLeft;
        _devCode = res.devCode;
        _info = 'A new 6-digit code was sent to ${_maskedEmail ?? _email.text.trim()}.';
      } else {
        _error = res.message;
      }
    });
    if (res.ok) _startCooldown(res.cooldownSeconds);
  }

  Future<void> _verifyAndSubmit() async {
    final code = _otp.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit Gmail OTP code.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _info = null;
    });

    final email = _email.text.trim().toLowerCase();
    final ver = await widget.service.verifyStaffOtp(email: email, code: code);
    if (!mounted) return;
    if (!ver.ok || (ver.token ?? '').isEmpty) {
      setState(() {
        _saving = false;
        _error = ver.message;
      });
      return;
    }

    try {
      await widget.service.createUser(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        middleName: _middle.text.trim(),
        contactNumber: _contact.text.trim().replaceAll(RegExp(r'[\s-]'), ''),
        age: int.parse(_age.text.trim()),
        email: email,
        username: _user.text.trim(),
        password: _pw.text,
        role: _role,
        otpToken: ver.token,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(
        _otpStep ? 'Verify Staff Gmail OTP' : 'Create Staff / Clinician Account',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _key,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: fade(p.danger, 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_error!, style: TextStyle(color: p.danger)),
                  ),
                ],
                if (_info != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: fade(p.primary, 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_info!, style: TextStyle(color: p.primary, fontSize: 13)),
                  ),
                ],
                if (!_otpStep) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _role,
                    decoration: const InputDecoration(labelText: 'Account role'),
                    items: const [
                      DropdownMenuItem(value: 'medical_reviewer', child: Text('Medical Reviewer')),
                      DropdownMenuItem(value: 'administrator', child: Text('Administrator')),
                      DropdownMenuItem(value: 'patient', child: Text('Patient')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _role = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _first,
                    decoration: const InputDecoration(labelText: 'First name'),
                    validator: (v) => Validators.name(v, label: 'First name'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _last,
                    decoration: const InputDecoration(labelText: 'Last name'),
                    validator: (v) => Validators.name(v, label: 'Last name'),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _middle,
                    decoration: const InputDecoration(labelText: 'Middle name (optional)'),
                    validator: (v) => Validators.name(v, label: 'Middle name', required: false),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: _contact,
                          decoration: const InputDecoration(labelText: 'Contact (09XXXXXXXXX)'),
                          validator: Validators.contact,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: _age,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Age'),
                          validator: Validators.age,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Gmail address (for OTP verification)'),
                    validator: Validators.email,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _user,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: Validators.username,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _pw,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Temporary password'),
                    validator: Validators.password,
                  ),
                ] else ...[
                  if (_devCode != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: fade(p.success, 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Local preview OTP code: $_devCode',
                        style: TextStyle(color: p.success, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                  TextFormField(
                    controller: _otp,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: '6-digit Gmail OTP',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Resends left: $_resendsLeft',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                      TextButton(
                        onPressed: (_saving || _cooldown > 0 || _resendsLeft <= 0)
                            ? null
                            : _resendOtp,
                        child: Text(_cooldown > 0 ? 'Resend OTP (${_cooldown}s)' : 'Resend OTP'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (_otpStep)
          TextButton(
            onPressed: _saving
                ? null
                : () => setState(() {
                      _otpStep = false;
                      _otp.clear();
                      _error = null;
                      _info = null;
                    }),
            child: const Text('Back to details'),
          )
        else
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
        FilledButton(
          onPressed: _saving ? null : (_otpStep ? _verifyAndSubmit : _requestOtp),
          child: Text(
            _saving
                ? (_otpStep ? 'Verifying...' : 'Sending OTP...')
                : (_otpStep ? 'Verify OTP & Create account' : 'Continue & Send OTP'),
          ),
        ),
      ],
    );
  }
}

class _ConditionsCard extends StatefulWidget {
  final List<AdminConditionItem> conditions;
  final VoidCallback onAdd;
  final ValueChanged<AdminConditionItem> onEdit;

  const _ConditionsCard({
    required this.conditions,
    required this.onAdd,
    required this.onEdit,
  });

  @override
  State<_ConditionsCard> createState() => _ConditionsCardState();
}

class _ConditionsCardState extends State<_ConditionsCard> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = widget.conditions.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.code.toLowerCase().contains(q) ||
          c.category.toLowerCase().contains(q);
    }).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.medical_information_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Skin Conditions Catalog (${filtered.length}/${widget.conditions.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
              ),
              Semantics(
                button: true,
                label: 'Add skin condition',
                child: FilledButton.icon(
                  onPressed: widget.onAdd,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Condition'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Filter by name, code, or category...',
              prefixIcon: Icon(Icons.search_rounded, size: 19),
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            Text('No matching conditions found.', style: TextStyle(color: p.muted))
          else
            for (var i = 0; i < filtered.length; i++) ...[
              if (i > 0) const Divider(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                filtered[i].name,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Chip(
                              label: Text(filtered[i].isActive ? 'Active' : 'Hidden'),
                              visualDensity: VisualDensity.compact,
                              backgroundColor: filtered[i].isActive
                                  ? fade(p.success, 0.14)
                                  : fade(p.muted, 0.16),
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: filtered[i].isActive ? p.success : p.muted,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Code: ${filtered[i].code} · Category: ${filtered[i].category}',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          filtered[i].description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: p.ink),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    button: true,
                    label: 'Edit ${filtered[i].name}',
                    child: OutlinedButton.icon(
                      onPressed: () => widget.onEdit(filtered[i]),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34)),
                    ),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }
}

class _ConditionUpsertDialog extends StatefulWidget {
  final AdminService service;
  final AdminConditionItem? existing;

  const _ConditionUpsertDialog({required this.service, this.existing});

  @override
  State<_ConditionUpsertDialog> createState() => _ConditionUpsertDialogState();
}

class _ConditionUpsertDialogState extends State<_ConditionUpsertDialog> {
  final _key = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.existing?.code ?? '');
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _category =
      TextEditingController(text: widget.existing?.category ?? 'Inflammatory');
  late final _description =
      TextEditingController(text: widget.existing?.description ?? '');
  late final _signs = TextEditingController(
      text: widget.existing?.commonSigns.join(', ') ?? '');
  late final _refUrl =
      TextEditingController(text: widget.existing?.referenceUrl ?? '');
  late final _refSource =
      TextEditingController(text: widget.existing?.referenceSource ?? '');
  late bool _isActive = widget.existing?.isActive ?? true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _category.dispose();
    _description.dispose();
    _signs.dispose();
    _refUrl.dispose();
    _refSource.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_key.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final signs = _signs.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    try {
      if (widget.existing == null) {
        await widget.service.createCondition(
          code: _code.text,
          name: _name.text,
          category: _category.text,
          description: _description.text,
          commonSigns: signs,
          referenceUrl: _refUrl.text,
          referenceSource: _refSource.text,
          isActive: _isActive,
        );
      } else {
        await widget.service.updateCondition(
          widget.existing!.conditionId,
          code: _code.text,
          name: _name.text,
          category: _category.text,
          description: _description.text,
          commonSigns: signs,
          referenceUrl: _refUrl.text,
          referenceSource: _refSource.text,
          isActive: _isActive,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String? _lenValidator(String? v, String label, int min, int max) {
    final s = (v ?? '').trim();
    if (s.length < min || s.length > max) {
      return '$label must be $min–$max characters.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final isEdit = widget.existing != null;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(
        isEdit ? 'Edit Skin Condition' : 'Add Skin Condition',
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _key,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: fade(p.danger, 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_error!, style: TextStyle(color: p.danger)),
                  ),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _code,
                        decoration: const InputDecoration(labelText: 'Code (e.g. contact_dermatitis)'),
                        validator: (v) => _lenValidator(v, 'Code', 2, 30),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _category,
                        decoration: const InputDecoration(labelText: 'Category'),
                        validator: (v) => _lenValidator(v, 'Category', 2, 30),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Condition name'),
                  validator: (v) => _lenValidator(v, 'Name', 2, 80),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Clinical summary / description'),
                  validator: (v) => _lenValidator(v, 'Description', 5, 1000),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _signs,
                  decoration: const InputDecoration(
                    labelText: 'Common signs (comma-separated)',
                    hintText: 'Redness, Itching, Dry patches',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _refSource,
                        decoration: const InputDecoration(labelText: 'Reference source (optional)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _refUrl,
                        decoration: const InputDecoration(labelText: 'Reference URL (optional)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Visible in public Conditions catalog'),
                  value: _isActive,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'Saving...' : (isEdit ? 'Save changes' : 'Add condition')),
        ),
      ],
    );
  }
}
