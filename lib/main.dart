import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme.dart';
import 'screens/app_shell.dart';
import 'screens/splash_screen.dart';

void main() => runApp(const DermaScreenApp());

class DermaScreenApp extends StatefulWidget {
  const DermaScreenApp({super.key});

  @override
  State<DermaScreenApp> createState() => _DermaScreenAppState();
}

class _DermaScreenAppState extends State<DermaScreenApp> {
  static const _prefKey = 'dermascreen_dark_mode';
  ThemeMode _mode = ThemeMode.light;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isDark = prefs.getBool(_prefKey);
      if (mounted && isDark != null) {
        setState(() => _mode = isDark ? ThemeMode.dark : ThemeMode.light);
      }
    } catch (_) {}
  }

  Future<void> _toggleTheme() async {
    final nextDark = _mode != ThemeMode.dark;
    setState(() => _mode = nextDark ? ThemeMode.dark : ThemeMode.light);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, nextDark);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DermaScreen',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: _mode,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _showSplash
            ? SplashScreen(
                key: const ValueKey('splash'),
                onFinished: () {
                  if (mounted) setState(() => _showSplash = false);
                },
              )
            : AppShell(
                key: const ValueKey('shell'),
                isDarkMode: _mode == ThemeMode.dark,
                onToggleTheme: _toggleTheme,
              ),
      ),
    );
  }
}
