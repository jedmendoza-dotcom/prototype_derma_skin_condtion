import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'user_avatar.dart';

/// Facebook-inspired fixed clinical top navigation bar with Light/Dark toggle.
/// Page indexes: 0 = home feed, 1 = login, 2 = register.
/// Center feed tabs on Home: 0 = Clinical Feed, 1 = Screen Skin, 2 = Conditions, 3 = My Records.
class GlassAppBar extends StatelessWidget {
  final int index;
  final int activeFeedTab;
  final ValueChanged<int> onSelect;
  final ValueChanged<int>? onFeedTab;
  final String? username;
  final VoidCallback onLogout;
  final ValueChanged<String>? onSearchChanged;
  final String searchQuery;
  final VoidCallback? onShowRedFlags;
  final bool isDarkMode;
  final VoidCallback? onToggleTheme;
  final bool isAdmin;
  final bool isReviewer;
  final VoidCallback? onOpenProfile;

  const GlassAppBar({
    super.key,
    required this.index,
    this.activeFeedTab = 0,
    required this.onSelect,
    this.onFeedTab,
    required this.username,
    required this.onLogout,
    this.onSearchChanged,
    this.searchQuery = '',
    this.onShowRedFlags,
    this.isDarkMode = false,
    this.onToggleTheme,
    this.isAdmin = false,
    this.isReviewer = false,
    this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final loggedIn = username != null;
    final p = AppColors.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final wide = w >= 980;
        final medium = w >= 700;

        return Container(
          padding: EdgeInsets.only(
            top: topPad,
            left: medium ? 16 : 12,
            right: medium ? 16 : 8,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.line)),
            boxShadow: [
              BoxShadow(
                color: fade(Colors.black, isDarkMode ? .25 : .05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: SizedBox(
            height: kBarHeight,
            child: Row(
              children: [
                _BrandLogo(
                  compact: !medium,
                  onTap: () {
                    onSelect(0);
                    onFeedTab?.call(0);
                  },
                ),
                if (index == 0 && medium && onSearchChanged != null) ...[
                  const SizedBox(width: 12),
                  if (wide)
                    _SearchPill(
                      width: w >= 1160 ? 230 : 170,
                      initialValue: searchQuery,
                      onChanged: onSearchChanged!,
                    )
                  else
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _SearchPill(
                          width: 210,
                          initialValue: searchQuery,
                          onChanged: onSearchChanged!,
                        ),
                      ),
                    ),
                ],
                if (wide) ...[
                  const Spacer(),
                  _CenterTabs(
                    activeTab: index == 0 ? activeFeedTab : -1,
                    onTap: (tab) {
                      if (index != 0) onSelect(0);
                      onFeedTab?.call(tab);
                    },
                  ),
                  const Spacer(),
                ] else if (index != 0 || !medium || onSearchChanged == null)
                  const Spacer()
                else
                  const SizedBox(width: 8),
                if (onToggleTheme != null) ...[
                  _CircleAction(
                    tooltip: isDarkMode ? 'Switch to light mode' : 'Switch to dark mode',
                    icon: isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                    onTap: onToggleTheme!,
                  ),
                  const SizedBox(width: 8),
                ],
                if (medium) ...[
                  if (!loggedIn) ...[
                    _PillButton(
                      label: 'Sign in',
                      selected: index == 1,
                      primary: false,
                      onTap: () => onSelect(1),
                    ),
                    const SizedBox(width: 8),
                    _PillButton(
                      label: 'Register',
                      selected: index == 2,
                      primary: true,
                      onTap: () => onSelect(2),
                    ),
                  ] else ...[
                    _CircleAction(
                      tooltip: 'New skin screening',
                      icon: Icons.add_a_photo_rounded,
                      highlight: true,
                      onTap: () => onFeedTab?.call(1),
                    ),
                    const SizedBox(width: 8),
                    if (isReviewer) ...[
                      _CircleAction(
                        tooltip: 'Medical Review Queue',
                        icon: Icons.rate_review_rounded,
                        highlight: true,
                        onTap: () => onFeedTab?.call(5),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (isAdmin) ...[
                      _CircleAction(
                        tooltip: 'Admin Dashboard',
                        icon: Icons.admin_panel_settings_rounded,
                        highlight: true,
                        onTap: () => onFeedTab?.call(4),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (onShowRedFlags != null) ...[
                      _CircleAction(
                        tooltip: 'Emergency red flags & safety',
                        icon: Icons.health_and_safety_outlined,
                        onTap: onShowRedFlags!,
                      ),
                      const SizedBox(width: 8),
                    ],
                    _UserPill(
                      username: username!,
                      onTap: onOpenProfile ?? () => onFeedTab?.call(3),
                    ),
                    const SizedBox(width: 8),
                    _CircleAction(
                      tooltip: 'Sign out',
                      icon: Icons.logout_rounded,
                      onTap: onLogout,
                    ),
                  ],
                ] else ...[
                  if (loggedIn) ...[
                    _CircleAction(
                      tooltip: 'New screening',
                      icon: Icons.add_a_photo_rounded,
                      highlight: true,
                      onTap: () => onFeedTab?.call(1),
                    ),
                    const SizedBox(width: 4),
                  ],
                  _MobileMenu(
                    loggedIn: loggedIn,
                    isAdmin: isAdmin,
                    isReviewer: isReviewer,
                    onSelect: onSelect,
                    onFeedTab: onFeedTab,
                    onOpenProfile: onOpenProfile,
                    onLogout: onLogout,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BrandLogo extends StatelessWidget {
  final bool compact;
  final VoidCallback onTap;
  const _BrandLogo({required this.compact, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Semantics(
      button: true,
      label: 'DermaScreen home',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                boxShadow: [
                  BoxShadow(
                    color: fade(p.primary, .25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.asset(
                'assets/images/app_icon.png',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [p.primary, p.primaryDark],
                    ),
                  ),
                  child: const Icon(
                    Icons.local_hospital_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.4,
                      height: 1.05,
                    ),
                    children: [
                      TextSpan(text: 'Derma', style: TextStyle(color: p.primary)),
                      TextSpan(text: 'Screen', style: TextStyle(color: p.ink)),
                    ],
                  ),
                ),
                if (!compact)
                  Text(
                    'DERMATOLOGY PORTAL',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: p.muted,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _SearchPill extends StatefulWidget {
  final double width;
  final String initialValue;
  final ValueChanged<String> onChanged;
  const _SearchPill({
    this.width = 230,
    required this.initialValue,
    required this.onChanged,
  });

  @override
  State<_SearchPill> createState() => _SearchPillState();
}

class _SearchPillState extends State<_SearchPill> {
  late final TextEditingController _ctl =
      TextEditingController(text: widget.initialValue);

  @override
  void didUpdateWidget(covariant _SearchPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != _ctl.text) {
      _ctl.value = TextEditingValue(
        text: widget.initialValue,
        selection: TextSelection.collapsed(offset: widget.initialValue.length),
      );
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return SizedBox(
      width: widget.width,
      height: 40,
      child: TextField(
        controller: _ctl,
        onChanged: widget.onChanged,
        style: TextStyle(fontSize: 14, color: p.ink),
        decoration: InputDecoration(
          hintText: 'Search skin conditions...',
          hintStyle: TextStyle(fontSize: 13.5, color: p.muted),
          prefixIcon: Icon(Icons.search_rounded, size: 19, color: p.muted),
          suffixIcon: _ctl.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: Icon(Icons.close_rounded, size: 16, color: p.muted),
                  onPressed: () {
                    _ctl.clear();
                    widget.onChanged('');
                  },
                ),
          filled: true,
          fillColor: p.bg,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide(color: p.primary, width: 1.2),
          ),
        ),
      ),
    );
  }
}

class _CenterTabs extends StatelessWidget {
  final int activeTab;
  final ValueChanged<int> onTap;
  const _CenterTabs({required this.activeTab, required this.onTap});

  static const _tabs = [
    (0, Icons.home_rounded, 'Clinical Feed'),
    (1, Icons.document_scanner_rounded, 'Skin Screening'),
    (2, Icons.medical_services_rounded, 'Conditions'),
    (3, Icons.assignment_rounded, 'My Records'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final t in _tabs)
          _FbNavTab(
            icon: t.$2,
            tooltip: t.$3,
            active: activeTab == t.$1,
            onTap: () => onTap(t.$1),
          ),
      ],
    );
  }
}

class _FbNavTab extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  const _FbNavTab({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  @override
  State<_FbNavTab> createState() => _FbNavTabState();
}

class _FbNavTabState extends State<_FbNavTab> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Semantics(
      button: true,
      selected: widget.active,
      label: widget.tooltip,
      child: Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 84,
            height: kBarHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  decoration: BoxDecoration(
                    color: _hover && !widget.active ? p.bg : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Icon(
                      widget.icon,
                      size: 25,
                      color: widget.active ? p.primary : p.muted,
                    ),
                  ),
                ),
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: widget.active ? 3 : 0,
                    decoration: BoxDecoration(
                      color: p.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _CircleAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlight;

  const _CircleAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: highlight ? p.primarySoft : p.hoverBg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Icon(
                icon,
                size: 20,
                color: highlight ? p.primary : p.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final String label;
  final bool selected;
  final bool primary;
  final VoidCallback onTap;

  const _PillButton({
    required this.label,
    required this.selected,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final bg = primary ? p.primary : (selected ? p.primarySoft : p.hoverBg);
    final fg = primary ? Colors.white : (selected ? p.primary : p.ink);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UserPill extends StatelessWidget {
  final String username;
  final VoidCallback onTap;
  const _UserPill({required this.username, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return Semantics(
      button: true,
      label: 'Open profile for $username',
      child: Material(
        color: p.hoverBg,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                UserAvatar(
                  username: username,
                  radius: 14,
                  showOnlineDot: true,
                ),
                const SizedBox(width: 8),
                Text(
                  username,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileMenu extends StatelessWidget {
  final bool loggedIn;
  final bool isAdmin;
  final bool isReviewer;
  final ValueChanged<int> onSelect;
  final ValueChanged<int>? onFeedTab;
  final VoidCallback? onOpenProfile;
  final VoidCallback onLogout;

  const _MobileMenu({
    required this.loggedIn,
    this.isAdmin = false,
    this.isReviewer = false,
    required this.onSelect,
    this.onFeedTab,
    this.onOpenProfile,
    required this.onLogout,
  });

  PopupMenuItem<int> _item(BuildContext context, int value, String label, IconData icon) {
    final p = AppColors.of(context);
    return PopupMenuItem<int>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: p.primary),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return PopupMenuButton<int>(
      icon: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: p.hoverBg,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.menu_rounded, size: 22, color: p.ink),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (v) {
        if (v == -1) {
          onLogout();
        } else if (v == -2) {
          onOpenProfile?.call();
        } else if (v >= 10) {
          onSelect(0);
          onFeedTab?.call(v - 10);
        } else {
          onSelect(v);
        }
      },
      itemBuilder: (_) => <PopupMenuEntry<int>>[
        _item(context, 0, 'Clinical Feed', Icons.home_rounded),
        _item(context, 12, 'Conditions Directory', Icons.medical_services_rounded),
        if (!loggedIn) ...[
          _item(context, 1, 'Sign in', Icons.login_rounded),
          _item(context, 2, 'Create account', Icons.person_add_alt_1_rounded),
        ] else ...[
          _item(context, 11, 'Start skin screening', Icons.document_scanner_rounded),
          _item(context, 13, 'My screening records', Icons.assignment_rounded),
          if (isReviewer) _item(context, 15, 'Medical review queue', Icons.rate_review_rounded),
          if (isAdmin) _item(context, 14, 'Admin dashboard', Icons.admin_panel_settings_rounded),
          if (onOpenProfile != null) _item(context, -2, 'Profile & password', Icons.manage_accounts_rounded),
          const PopupMenuDivider(),
          _item(context, -1, 'Sign out', Icons.logout_rounded),
        ],
      ],
    );
  }
}
