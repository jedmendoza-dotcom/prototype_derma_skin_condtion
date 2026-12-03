import 'dart:ui';

import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/app_background.dart';
import '../widgets/glass_app_bar.dart';
import 'admin_page.dart';
import 'history_page.dart';
import 'home_page.dart';
import 'login_page.dart';
import 'profile_dialog.dart';
import 'register_page.dart';
import 'reviewer_page.dart';
import 'scan_page.dart';

/// Keeps the Facebook-style clinical navigation bar fixed while switching
/// smoothly between the Home portal feed, Login, and Register views.
class AppShell extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback? onToggleTheme;

  const AppShell({
    super.key,
    this.isDarkMode = false,
    this.onToggleTheme,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _auth = AuthService();
  int _index = 0; // 0 home, 1 login, 2 register
  int _feedTab = 0; // 0 feed, 2 conditions
  int _scrollConditionsTick = 0;
  int _scrollRedFlagsTick = 0;
  int _historyRefreshTick = 0;
  String _searchQuery = '';
  String? _user;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final u = await _auth.restoreSession();
    if (!mounted || u == null) return;
    setState(() => _user = u);
    await _auth.fetchProfile();
    await _auth.fetchAvatar();
    if (mounted) setState(() {});
  }

  void _go(int i) {
    if (i == _index) return;
    if (_user != null && i != 0) return; // signed-in users don't need auth pages
    setState(() => _index = i);
  }

  Future<void> _handleFeedTab(int tab) async {
    if (tab == 0) {
      setState(() {
        _index = 0;
        _feedTab = 0;
      });
      return;
    }
    if (tab == 2) {
      setState(() {
        _index = 0;
        _feedTab = 2;
        _scrollConditionsTick++;
      });
      return;
    }
    if (_user == null) {
      setState(() => _index = 1);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Please sign in to access patient screening and records.'),
        ),
      );
      return;
    }
    if (tab == 1) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ScanPage(
            baseUrl: AuthService.baseUrl,
            getToken: AuthService.getAccessToken,
          ),
        ),
      );
      if (mounted) setState(() => _historyRefreshTick++);
    } else if (tab == 3) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => HistoryPage(
            baseUrl: AuthService.baseUrl,
            getToken: AuthService.getAccessToken,
          ),
        ),
      );
      if (mounted) setState(() => _historyRefreshTick++);
    } else if (tab == 4 && AuthService.isAdmin) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AdminPage(
            baseUrl: AuthService.baseUrl,
            getToken: AuthService.getAccessToken,
            currentUsername: _user!,
          ),
        ),
      );
    } else if (tab == 5 && AuthService.isReviewer) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReviewerPage(
            baseUrl: AuthService.baseUrl,
            getToken: AuthService.getAccessToken,
          ),
        ),
      );
    }
  }

  Future<void> _onLoggedIn(String username) async {
    setState(() {
      _user = username;
      _index = 0;
      _feedTab = 0;
    });
    final portal = AuthService.isAdmin
        ? 'Administrator Dashboard'
        : (AuthService.isReviewer ? 'Medical Reviewer Queue' : 'Patient Portal');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('Signed in to $portal as $username'),
      ),
    );
    await _auth.fetchProfile();
    await _auth.fetchAvatar();
    if (mounted) setState(() {});
  }

  Future<void> _uploadAvatar() async {
    final res = await pickAndUploadProfilePhoto(_auth);
    if (!mounted || res == 'cancelled') return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(res ?? 'Profile photo updated!'),
      ),
    );
  }

  Future<void> _openProfile() async {
    await showProfileDialog(context, _auth);
    if (mounted) setState(() {});
  }

  Future<void> _logout() async {
    await _auth.logout();
    if (!mounted) return;
    setState(() {
      _user = null;
      _index = 0;
      _feedTab = 0;
    });
  }

  Widget _page() {
    switch (_index) {
      case 1:
        return LoginPage(
          key: const ValueKey('login'),
          onNavigate: _go,
          onLoggedIn: _onLoggedIn,
        );
      case 2:
        return RegisterPage(
          key: const ValueKey('register'),
          onNavigate: _go,
        );
      default:
        return HomePage(
          key: const ValueKey('home'),
          onNavigate: _go,
          username: _user,
          searchQuery: _searchQuery,
          onSearchChanged: (q) => setState(() => _searchQuery = q),
          scrollConditionsTick: _scrollConditionsTick,
          scrollRedFlagsTick: _scrollRedFlagsTick,
          externalHistoryTick: _historyRefreshTick,
          onOpenAdmin: AuthService.isAdmin ? () => _handleFeedTab(4) : null,
          onOpenReviewer: AuthService.isReviewer ? () => _handleFeedTab(5) : null,
          onOpenProfile: _user != null ? _openProfile : null,
          onUploadAvatar: _user != null ? _uploadAvatar : null,
        );
    }
  }

  Widget _transition(Widget child, Animation<double> animation) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.985, end: 1).animate(curved),
        child: AnimatedBuilder(
          animation: curved,
          child: child,
          builder: (context, c) {
            final sigma = (1 - curved.value) * 4;
            if (sigma < 0.05) return c!;
            return ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: c,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        asset: _index == 0 ? 'assets/images/bg_dashboard.png' : null,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: _transition,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                child: _page(),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: GlassAppBar(
                index: _index,
                activeFeedTab: _feedTab,
                onSelect: _go,
                onFeedTab: _handleFeedTab,
                username: _user,
                onLogout: _logout,
                searchQuery: _searchQuery,
                onSearchChanged: (q) => setState(() {
                  _searchQuery = q;
                  if (q.trim().isNotEmpty) _feedTab = 2;
                }),
                onShowRedFlags: () => setState(() {
                  _index = 0;
                  _scrollRedFlagsTick++;
                }),
                isDarkMode: widget.isDarkMode,
                onToggleTheme: widget.onToggleTheme,
                isAdmin: _user != null && AuthService.isAdmin,
                isReviewer: _user != null && AuthService.isReviewer,
                onOpenProfile: _user != null ? _openProfile : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
