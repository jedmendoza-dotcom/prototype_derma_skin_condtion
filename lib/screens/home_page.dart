import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/skin_conditions.dart';
import '../services/auth_service.dart';
import '../services/condition_service.dart';
import '../widgets/history_section.dart';
import '../widgets/smart_image.dart';
import '../widgets/user_avatar.dart';
import 'history_page.dart';
import 'scan_page.dart';

class HomePage extends StatefulWidget {
  final ValueChanged<int> onNavigate;
  final String? username;
  final String searchQuery;
  final ValueChanged<String>? onSearchChanged;
  final int scrollConditionsTick;
  final int scrollRedFlagsTick;
  final int externalHistoryTick;
  final VoidCallback? onOpenAdmin;
  final VoidCallback? onOpenReviewer;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onUploadAvatar;

  const HomePage({
    super.key,
    required this.onNavigate,
    this.username,
    this.searchQuery = '',
    this.onSearchChanged,
    this.scrollConditionsTick = 0,
    this.scrollRedFlagsTick = 0,
    this.externalHistoryTick = 0,
    this.onOpenAdmin,
    this.onOpenReviewer,
    this.onOpenProfile,
    this.onUploadAvatar,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _conditionsKey = GlobalKey();
  final _howItWorksKey = GlobalKey();
  final _disclaimerKey = GlobalKey();
  int _historyTick = 0;
  String _selectedCategory = 'All';
  List<SkinCondition> _conditions = kSkinConditions;

  @override
  void initState() {
    super.initState();
    _loadConditions();
  }

  Future<void> _loadConditions() async {
    final loaded = await ConditionService.fetchConditions(AuthService.baseUrl);
    if (mounted && loaded.isNotEmpty) {
      setState(() => _conditions = loaded);
    }
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollConditionsTick != widget.scrollConditionsTick) {
      _scrollTo(_conditionsKey);
    }
    if (oldWidget.scrollRedFlagsTick != widget.scrollRedFlagsTick) {
      _scrollTo(_disclaimerKey);
    }
    if (oldWidget.externalHistoryTick != widget.externalHistoryTick) {
      setState(() => _historyTick++);
    }
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 550),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _startScreening() async {
    if (widget.username == null) {
      widget.onNavigate(1);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ScanPage(
          baseUrl: AuthService.baseUrl,
          getToken: AuthService.getAccessToken,
        ),
      ),
    );
    if (mounted) setState(() => _historyTick++);
  }

  Future<void> _openRecords() async {
    if (widget.username == null) {
      widget.onNavigate(1);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HistoryPage(
          baseUrl: AuthService.baseUrl,
          getToken: AuthService.getAccessToken,
        ),
      ),
    );
    if (mounted) setState(() => _historyTick++);
  }

  List<SkinCondition> get _filteredConditions {
    final q = widget.searchQuery.trim().toLowerCase();
    return _conditions.where((c) {
      final catOk = _selectedCategory == 'All' || c.category == _selectedCategory;
      if (!catOk) return false;
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) ||
          c.category.toLowerCase().contains(q) ||
          c.summary.toLowerCase().contains(q) ||
          c.signs.any((s) => s.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final topPad = barInset(context);
    final categories = ['All', ...{for (final c in _conditions) c.category}];
    final filtered = _filteredConditions;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final showLeftRail = width >= 1140;
        final showRightRail = width >= 880;

        final feedColumn = ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ClinicPageHeader(
                username: widget.username,
                onStart: _startScreening,
                onRegister: () => widget.onNavigate(2),
                onLogin: () => widget.onNavigate(1),
                onBrowse: () => _scrollTo(_conditionsKey),
              ),
              if (!showLeftRail && widget.username != null) ...[
                const SizedBox(height: 14),
                _FacebookProfileBannerCard(
                  username: widget.username!,
                  onOpenProfile: widget.onOpenProfile,
                  onUploadAvatar: widget.onUploadAvatar,
                ),
              ],
              const SizedBox(height: 14),
              _ScreeningComposerCard(
                username: widget.username,
                onStart: _startScreening,
                onRecords: _openRecords,
                onOpenProfile: widget.onOpenProfile,
              ),
              const SizedBox(height: 14),
              _TriageHighlightsStrip(key: _howItWorksKey, onStart: _startScreening),
              if (widget.username != null) ...[
                const SizedBox(height: 14),
                HistorySection(
                  baseUrl: AuthService.baseUrl,
                  getToken: AuthService.getAccessToken,
                  refreshTick: _historyTick,
                ),
              ],
              const SizedBox(height: 14),
              _ConditionsFeedHeader(
                key: _conditionsKey,
                categories: categories,
                selected: _selectedCategory,
                searchQuery: widget.searchQuery,
                resultCount: filtered.length,
                onSelectCategory: (cat) => setState(() => _selectedCategory = cat),
                onClearSearch: () => widget.onSearchChanged?.call(''),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                Container(
                  padding: const EdgeInsets.all(28),
                  decoration: fbCardDecoration(context, radius: 10),
                  child: Column(
                    children: [
                      Icon(Icons.search_off_rounded, size: 40, color: p.muted),
                      const SizedBox(height: 10),
                      const Text(
                        'No matching skin conditions',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Try clearing your search or selecting "All" categories.',
                        style: TextStyle(color: p.muted),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () {
                          setState(() => _selectedCategory = 'All');
                          widget.onSearchChanged?.call('');
                        },
                        child: const Text('Reset filters'),
                      ),
                    ],
                  ),
                )
              else
                for (final c in filtered) ...[
                  _ConditionFeedPost(
                    condition: c,
                    loggedIn: widget.username != null,
                    onScreen: _startScreening,
                  ),
                  const SizedBox(height: 14),
                ],
              if (!showRightRail) ...[
                _ClinicalAdvisoryCard(key: _disclaimerKey),
                const SizedBox(height: 14),
              ],
              const _PortalFooter(),
            ],
          ),
        );

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            showRightRail ? 16 : 12,
            topPad + 16,
            showRightRail ? 16 : 12,
            24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1320),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (showLeftRail) ...[
                    SizedBox(
                      width: 268,
                      child: _LeftSidebar(
                        username: widget.username,
                        onStart: _startScreening,
                        onRecords: _openRecords,
                        onHowItWorks: () => _scrollTo(_howItWorksKey),
                        onConditions: () => _scrollTo(_conditionsKey),
                        onRedFlags: () => _scrollTo(_disclaimerKey),
                        onLogin: () => widget.onNavigate(1),
                        onOpenAdmin: widget.onOpenAdmin,
                        onOpenReviewer: widget.onOpenReviewer,
                        onOpenProfile: widget.onOpenProfile,
                        onUploadAvatar: widget.onUploadAvatar,
                      ),
                    ),
                    const SizedBox(width: 20),
                  ],
                  Flexible(child: feedColumn),
                  if (showRightRail) ...[
                    const SizedBox(width: 20),
                    SizedBox(
                      width: 288,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ClinicalAdvisoryCard(key: _disclaimerKey),
                          const SizedBox(height: 14),
                          _DepartmentDirectoryCard(
                            conditions: _conditions,
                            onSelectCondition: (name) {
                              setState(() => _selectedCategory = 'All');
                              widget.onSearchChanged?.call(name);
                              _scrollTo(_conditionsKey);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ───────────────────────── LEFT RAIL (FACEBOOK SHORTCUTS) ─────────────────────────

class _LeftSidebar extends StatelessWidget {
  final String? username;
  final VoidCallback onStart;
  final VoidCallback onRecords;
  final VoidCallback onHowItWorks;
  final VoidCallback onConditions;
  final VoidCallback onRedFlags;
  final VoidCallback onLogin;
  final VoidCallback? onOpenAdmin;
  final VoidCallback? onOpenReviewer;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onUploadAvatar;

  const _LeftSidebar({
    required this.username,
    required this.onStart,
    required this.onRecords,
    required this.onHowItWorks,
    required this.onConditions,
    required this.onRedFlags,
    required this.onLogin,
    this.onOpenAdmin,
    this.onOpenReviewer,
    this.onOpenProfile,
    this.onUploadAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final signedIn = username != null;
    final profile = AuthService.currentProfile;
    final displayName = signedIn
        ? ((profile != null && profile.fullName.isNotEmpty) ? profile.fullName : username!)
        : 'Patient Portal Guest';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: fbCardDecoration(context, radius: 10),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [p.primaryDark, p.primary, p.accent],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        UserAvatar(
                          username: username,
                          radius: 24,
                          showCameraBadge: signedIn,
                          onTap: signedIn ? (onUploadAvatar ?? onOpenProfile) : onLogin,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: signedIn ? (onOpenProfile ?? onRecords) : onLogin,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                                ),
                                Text(
                                  signedIn ? '@$username' : 'Sign in to save records',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.muted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (signedIn && (profile?.bio ?? '').isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        profile!.bio!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.muted, height: 1.35),
                      ),
                    ],
                    if (signedIn) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: onOpenProfile,
                              icon: const Icon(Icons.person_rounded, size: 15),
                              label: const Text('Profile', style: TextStyle(fontSize: 12)),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: onUploadAvatar ?? onOpenProfile,
                              icon: const Icon(Icons.add_a_photo_rounded, size: 14),
                              label: const Text('Photo', style: TextStyle(fontSize: 12)),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _SidebarItem(
          icon: Icons.photo_camera_front_rounded,
          color: p.primary,
          label: 'Start Skin Screening',
          subtitle: 'Photo + symptom triage',
          onTap: onStart,
        ),
        _SidebarItem(
          icon: Icons.folder_shared_rounded,
          color: p.accent,
          label: 'My Screening Records',
          subtitle: 'Results & follow-up notes',
          onTap: onRecords,
        ),
        _SidebarItem(
          icon: Icons.fact_check_rounded,
          color: const Color(0xFF7B6EF6),
          label: 'How Triage Works',
          subtitle: '4-step clinical flow',
          onTap: onHowItWorks,
        ),
        _SidebarItem(
          icon: Icons.local_hospital_rounded,
          color: p.success,
          label: 'Conditions Atlas',
          subtitle: 'Common PH skin conditions',
          onTap: onConditions,
        ),
        _SidebarItem(
          icon: Icons.emergency_rounded,
          color: p.danger,
          label: 'Emergency Red Flags',
          subtitle: 'When to visit the ER',
          onTap: onRedFlags,
        ),
        if (onOpenReviewer != null)
          _SidebarItem(
            icon: Icons.rate_review_rounded,
            color: p.primary,
            label: 'Medical Review Queue',
            subtitle: 'Clinician case verification',
            onTap: onOpenReviewer!,
          ),
        if (onOpenAdmin != null)
          _SidebarItem(
            icon: Icons.admin_panel_settings_rounded,
            color: p.primaryDark,
            label: 'Admin Dashboard',
            subtitle: 'Accounts, analytics & logs',
            onTap: onOpenAdmin!,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: Text(
            'DermaScreen Clinical Network · RA 10173 Data Privacy Protected · Screening aid only, not a diagnosis.',
            style: TextStyle(fontSize: 11.5, color: p.muted, height: 1.45),
          ),
        ),
      ],
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String subtitle;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon,
    required this.color,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Semantics(
      button: true,
      label: '$label — $subtitle',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: fade(color, .16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      Text(subtitle, style: TextStyle(color: p.muted, fontSize: 12)),
                    ],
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

// ───────────────────────── CENTER FEED: HOSPITAL PAGE HEADER ─────────────────────────

class _ClinicPageHeader extends StatelessWidget {
  final String? username;
  final VoidCallback onStart;
  final VoidCallback onRegister;
  final VoidCallback onLogin;
  final VoidCallback onBrowse;

  const _ClinicPageHeader({
    required this.username,
    required this.onStart,
    required this.onRegister,
    required this.onLogin,
    required this.onBrowse,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final signedIn = username != null;
    return Container(
      decoration: fbCardDecoration(context, radius: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 148,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SmartImage(
                  asset: 'assets/images/hero.jpg',
                  fallback: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [p.primaryDark, p.primary, p.accent],
                      ),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        fade(AppColors.primaryDark, .16),
                        fade(AppColors.primaryDark, .58),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: fade(Colors.white, .20),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: fade(Colors.white, .35)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.health_and_safety_rounded, color: Colors.white, size: 14),
                        SizedBox(width: 6),
                        Text(
                          'DERMATOLOGY & AI TRIAGE CENTER',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: fade(Colors.black, .35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Photo + Symptom Screening',
                      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: p.primarySoft, width: 2.5),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/app_icon.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: p.primary,
                          child: const Icon(Icons.local_hospital_rounded, color: Colors.white, size: 30),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Flexible(
                                child: Text(
                                  'DermaScreen Dermatology Portal',
                                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.3),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(Icons.verified_rounded, color: p.primary, size: 19),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            signedIn
                                ? 'Signed in as $username · Ready for skin triage & records'
                                : 'AI-assisted skin screening & clinical guidance for common conditions',
                            style: TextStyle(color: p.muted, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (signedIn)
                      FilledButton.icon(
                        onPressed: onStart,
                        icon: const Icon(Icons.document_scanner_rounded, size: 18),
                        label: const Text('Start Skin Screening'),
                      )
                    else ...[
                      FilledButton.icon(
                        onPressed: onRegister,
                        style: FilledButton.styleFrom(backgroundColor: p.greenAction),
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: const Text('Create Patient Account'),
                      ),
                      FilledButton.icon(
                        onPressed: onLogin,
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Sign In'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: onBrowse,
                      icon: const Icon(Icons.medical_services_outlined, size: 18),
                      label: const Text('Conditions Atlas'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── FACEBOOK-STYLE USER PROFILE BANNER (MOBILE/TABLET) ─────────────────────────

class _FacebookProfileBannerCard extends StatelessWidget {
  final String username;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onUploadAvatar;

  const _FacebookProfileBannerCard({
    required this.username,
    this.onOpenProfile,
    this.onUploadAvatar,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final profile = AuthService.currentProfile;
    final fullName = (profile != null && profile.fullName.isNotEmpty)
        ? profile.fullName
        : username;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: fbCardDecoration(context, radius: 10),
      child: Row(
        children: [
          UserAvatar(
            username: username,
            radius: 26,
            showCameraBadge: true,
            onTap: onUploadAvatar ?? onOpenProfile,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                ),
                Text(
                  '@$username${(profile?.email ?? '').isNotEmpty ? ' · ${profile!.email}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
                if ((profile?.bio ?? '').isNotEmpty)
                  Text(
                    profile!.bio!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: onUploadAvatar ?? onOpenProfile,
            icon: const Icon(Icons.add_a_photo_rounded, size: 16),
            label: const Text('Photo'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: onOpenProfile,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: const Text('Profile'),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── FACEBOOK-STYLE SCREENING COMPOSER ─────────────────────────

class _ScreeningComposerCard extends StatelessWidget {
  final String? username;
  final VoidCallback onStart;
  final VoidCallback onRecords;
  final VoidCallback? onOpenProfile;

  const _ScreeningComposerCard({
    required this.username,
    required this.onStart,
    required this.onRecords,
    this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        children: [
          Row(
            children: [
              UserAvatar(
                username: username,
                radius: 20,
                onTap: username != null ? onOpenProfile : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: onStart,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      username != null
                          ? 'Describe skin symptoms or upload a photo, $username...'
                          : 'Sign in to check skin symptoms or upload a photo...',
                      style: TextStyle(color: p.muted, fontSize: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: _ComposerButton(
                  icon: Icons.photo_library_rounded,
                  color: p.greenAction,
                  label: 'Skin Photo',
                  onTap: onStart,
                ),
              ),
              Expanded(
                child: _ComposerButton(
                  icon: Icons.checklist_rtl_rounded,
                  color: p.primary,
                  label: 'Symptom Form',
                  onTap: onStart,
                ),
              ),
              Expanded(
                child: _ComposerButton(
                  icon: Icons.assignment_rounded,
                  color: p.warning,
                  label: 'My Records',
                  onTap: onRecords,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _ComposerButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: p.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── CLINICAL HIGHLIGHTS ("STORIES" STRIP) ─────────────────────────

class _TriageHighlightsStrip extends StatelessWidget {
  final VoidCallback onStart;
  const _TriageHighlightsStrip({super.key, required this.onStart});

  static const _cards = [
    (
      '01',
      Icons.photo_camera_outlined,
      AppColors.primary,
      'Clear Photo',
      'Daylight close-up',
    ),
    (
      '02',
      Icons.checklist_rtl_rounded,
      AppColors.accent,
      'Symptoms',
      'Itch, duration & area',
    ),
    (
      '03',
      Icons.biotech_rounded,
      AppColors.success,
      'AI + Rules',
      'Quality & risk match',
    ),
    (
      '04',
      Icons.medical_services_outlined,
      Color(0xFF7B6EF6),
      'Next Steps',
      'When to see a doctor',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 17, color: p.primary),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Clinical Triage Protocol',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _cards.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final c = _cards[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onStart,
                  child: Container(
                    width: 144,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: c.$3,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(c.$2, color: Colors.white, size: 16),
                            ),
                            const Spacer(),
                            Text(
                              c.$1,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: fade(c.$3, .85),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(c.$4, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                        Text(
                          c.$5,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── CONDITIONS FEED HEADER & FILTER ─────────────────────────

class _ConditionsFeedHeader extends StatelessWidget {
  final List<String> categories;
  final String selected;
  final String searchQuery;
  final int resultCount;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onClearSearch;

  const _ConditionsFeedHeader({
    super.key,
    required this.categories,
    required this.selected,
    required this.searchQuery,
    required this.resultCount,
    required this.onSelectCategory,
    required this.onClearSearch,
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
              Icon(Icons.local_hospital_rounded, color: p.primary, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Dermatology Conditions Feed',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: p.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$resultCount shown',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Common skin conditions in the Philippines due to warm, humid climate and sun exposure.',
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          if (searchQuery.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Filtered by "${searchQuery.trim()}"',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.primary),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: onClearSearch,
                  child: Text(
                    'Clear',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.danger),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final cat in categories) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(cat),
                      selected: selected == cat,
                      onSelected: (_) => onSelectCategory(cat),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── CONDITION FACEBOOK POST CARD ─────────────────────────

class _ConditionFeedPost extends StatelessWidget {
  final SkinCondition condition;
  final bool loggedIn;
  final VoidCallback onScreen;

  const _ConditionFeedPost({
    required this.condition,
    required this.loggedIn,
    required this.onScreen,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = condition;
    return Container(
      decoration: fbCardDecoration(context, radius: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: fade(c.tint, .18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(c.icon, color: c.tint, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'DermaScreen Dermatology Dept.',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(Icons.verified_rounded, size: 15, color: p.primary),
                        ],
                      ),
                      Text(
                        'Clinical Reference · ${c.category}',
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: fade(c.tint, .16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    c.category,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: dark
                          ? Color.lerp(c.tint, Colors.white, .35)
                          : Color.lerp(c.tint, Colors.black, .22),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  c.summary,
                  style: TextStyle(fontSize: 14.5, height: 1.5, color: p.ink),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final s in c.signs)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: p.bg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.line),
                        ),
                        child: Text(
                          s,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            height: 185,
            child: SmartImage(
              asset: c.imageAsset,
              fallback: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c.tint, Color.lerp(c.tint, AppColors.primaryDark, .45)!],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -20,
                      bottom: -20,
                      child: Icon(c.icon, size: 150, color: fade(Colors.white, .14)),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: fade(Colors.white, .2),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(c.icon, size: 34, color: Colors.white),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.category.toUpperCase(),
                                  style: TextStyle(
                                    color: fade(Colors.white, .85),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  c.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onScreen,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.document_scanner_outlined, size: 18, color: p.primary),
                          const SizedBox(width: 6),
                          Text(
                            loggedIn ? 'Screen similar symptoms' : 'Sign in to screen',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: p.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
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

// ───────────────────────── RIGHT RAIL (ADVISORY + DIRECTORY) ─────────────────────────

class _ClinicalAdvisoryCard extends StatelessWidget {
  const _ClinicalAdvisoryCard({super.key});

  static const _redFlags = [
    'High fever or feeling severely unwell',
    'Rash spreading rapidly across the body',
    'Pus, warmth, or worsening pain',
    'Swelling of lips, eyes, or trouble breathing',
    'Condition on an infant under 1 year old',
  ];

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
              Icon(Icons.info_rounded, color: p.primary, size: 19),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Medical Notice',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'DermaScreen provides AI-assisted skin screening, not a clinical diagnosis. '
            'Always confirm results with a licensed dermatologist or physician.',
            style: TextStyle(fontSize: 13, height: 1.45, color: p.muted),
          ),
          const Divider(height: 22),
          Row(
            children: [
              Icon(Icons.emergency_rounded, color: p.danger, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Seek Urgent Care If',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: p.danger),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final flag in _redFlags)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('• ', style: TextStyle(color: p.danger, fontWeight: FontWeight.w800)),
                  Expanded(
                    child: Text(flag, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DepartmentDirectoryCard extends StatelessWidget {
  final List<SkinCondition> conditions;
  final ValueChanged<String> onSelectCondition;
  const _DepartmentDirectoryCard({
    required this.conditions,
    required this.onSelectCondition,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final preview = conditions.take(10).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fbCardDecoration(context, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: p.success, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Clinic Quick Index',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'AI Triage Engine Active · Tap a condition to filter feed',
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          for (final c in preview)
            Semantics(
              button: true,
              label: 'Filter feed by ${c.name}',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onSelectCondition(c.name),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: fade(c.tint, .18),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(c.icon, size: 15, color: c.tint),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        c.category,
                        style: TextStyle(fontSize: 11, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PortalFooter extends StatelessWidget {
  const _PortalFooter();

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        '© 2026 DermaScreen Dermatology Portal · ML-assisted skin screening',
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontSize: 12.5),
      ),
    );
  }
}
