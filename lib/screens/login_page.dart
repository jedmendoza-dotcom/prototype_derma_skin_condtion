import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/auth_service.dart';
import '../services/login_guard.dart';
import '../widgets/auth_layout.dart';
import 'forgot_password_page.dart';
import '../widgets/human_check.dart';
import '../widgets/password_field.dart';

class LoginPage extends StatefulWidget {
  final ValueChanged<int> onNavigate;
  final ValueChanged<String> onLoggedIn;

  const LoginPage({
    super.key,
    required this.onNavigate,
    required this.onLoggedIn,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _auth = AuthService();
  final _guard = LoginGuard();

  bool _remember = false;
  bool _human = false;
  bool _humanError = false;
  String? _captchaToken;
  String _captchaAnswer = '';
  int _captchaResetTick = 0;
  bool _loading = false;
  String? _error;
  DateTime? _lockedUntil;
  Timer? _timer;

  bool get _locked =>
      _lockedUntil != null && _lockedUntil!.isAfter(DateTime.now());

  Duration get _left =>
      _locked ? _lockedUntil!.difference(DateTime.now()) : Duration.zero;

  @override
  void initState() {
    super.initState();
    _loadLock();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadLock() async {
    final until = await _guard.activeLock();
    if (!mounted || until == null) return;
    setState(() => _lockedUntil = until);
    _startTicker();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_locked) {
        setState(() {});
        return;
      }
      t.cancel();
      await _guard.activeLock(); // clears the expired lock and the counter
      if (!mounted) return;
      setState(() {
        _lockedUntil = null;
        _error = null;
      });
    });
  }

  Future<void> _submit() async {
    if (_locked || _loading) return;
    final formOk = _formKey.currentState!.validate();
    setState(() => _humanError = !_human);
    if (!formOk || !_human) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final res = await _auth.login(
      _username.text.trim(),
      _password.text,
      remember: _remember,
      captchaToken: _captchaToken,
      captchaAnswer: _captchaAnswer,
    );
    if (!mounted) return;

    if (res.ok) {
      await _guard.reset();
      if (!mounted) return;
      widget.onLoggedIn(res.username ?? _username.text.trim());
      return;
    }

    // Server locked this account (423): sync UI countdown with server's lockedSeconds.
    if (res.lockedSeconds != null && res.lockedSeconds! > 0) {
      final until = DateTime.now().add(Duration(seconds: res.lockedSeconds!));
      setState(() {
        _loading = false;
        _human = false;
        _humanError = false;
        _captchaToken = null;
        _captchaAnswer = '';
        _captchaResetTick++;
        _lockedUntil = until;
        _error = null;
        _password.clear();
      });
      _startTicker();
      return;
    }

    // Server down / rate limited / CAPTCHA mismatch: tell the user, don't count toward lockout.
    if (res.networkError) {
      setState(() {
        _loading = false;
        _human = false;
        _humanError = false;
        _captchaToken = null;
        _captchaAnswer = '';
        _captchaResetTick++;
        _error = res.message;
      });
      return;
    }

    final f = await _guard.registerFailure();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _human = false;
      _humanError = false;
      _captchaToken = null;
      _captchaAnswer = '';
      _captchaResetTick++;
      if (f.lockedUntil != null) {
        _lockedUntil = f.lockedUntil;
        _error = null;
        _password.clear();
      } else {
        final n = res.attemptsLeft ?? f.attemptsLeft;
        _error = 'Incorrect username or password. '
            '$n attempt${n == 1 ? '' : 's'} left.';
      }
    });
    if (f.lockedUntil != null) _startTicker();
  }

  String get _countdown {
    final s = (_left.inMilliseconds / 1000).ceil();
    final mm = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  Widget _banner() {
    if (_locked) {
      return _Notice(
        key: const ValueKey('lock'),
        color: AppColors.danger,
        icon: Icons.lock_clock_rounded,
        title: 'Too many failed attempts',
        message: 'Sign-in is locked for your security. '
            'Try again in $_countdown.',
      );
    }
    if (_error != null) {
      return _Notice(
        key: ValueKey(_error),
        color: AppColors.danger,
        icon: Icons.error_outline_rounded,
        message: _error!,
      );
    }
    return const SizedBox.shrink(key: ValueKey('none'));
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final locked = _locked;
    final busy = locked || _loading;

    final form = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: dark ? p.primary : const Color(0xFF0B3B68),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person_rounded, color: Colors.white, size: 19),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Sign in to Patient Portal',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: dark ? fade(p.warning, .14) : const Color(0xFFFFF6E5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: dark ? fade(p.warning, .3) : const Color(0xFFFDE2B3),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: dark ? p.warning : const Color(0xFFB45309),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'New patient? Click Create new patient account below to get started.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: dark ? p.ink : const Color(0xFF78350F),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _username,
            enabled: !busy,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter your username' : null,
          ),
          const SizedBox(height: 10),
          PasswordField(
            controller: _password,
            label: 'Password',
            enabled: !busy,
            textInputAction: TextInputAction.next,
            validator: (v) =>
                (v == null || v.isEmpty) ? 'Enter your password' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _loading
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ForgotPasswordPage(),
                        ),
                      ),
              icon: const Icon(Icons.lock_reset_rounded, size: 17),
              label: const Text(
                'Forgot password?',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 6),
          HumanCheck(
            key: ValueKey(_captchaResetTick),
            baseUrl: AuthService.useMock ? null : AuthService.baseUrl,
            hasError: _humanError,
            enabled: !busy,
            onChanged: (v) => setState(() {
              _human = v;
              if (v) _humanError = false;
            }),
            onChallengeChanged: (tok, ans) {
              _captchaToken = tok;
              _captchaAnswer = ans;
            },
          ),
          if (_humanError)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                'Please type the matching characters shown above',
                style: TextStyle(color: p.danger, fontSize: 12.5),
              ),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: _banner(),
            ),
          ),
          const SizedBox(height: 10),
          _RememberMe(
            value: _remember,
            enabled: !busy,
            onChanged: (v) => setState(() => _remember = v),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: dark ? p.primary : const Color(0xFF0B3B68),
              minimumSize: const Size(double.infinity, 46),
              textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            icon: _loading
                ? const SizedBox.shrink()
                : const Icon(Icons.login_rounded, size: 18),
            label: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Text(locked ? 'Locked for $_countdown' : 'Sign In'),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),
          Center(
            child: FilledButton.icon(
              onPressed: busy ? null : () => widget.onNavigate(2),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.greenAction,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Create new patient account'),
            ),
          ),
          if (AuthService.useMock)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text(
                'Demo account: demo / Demo@1234',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ),
        ],
      ),
    );

    return AuthLayout(
      form: form,
      panelOnLeft: true,
      asset: 'assets/images/bg_login.png',
      welcomeLabel: 'Welcome to',
      title: 'DermaScreen Patient Portal',
      subtitle: 'Your Skin Health & Screening Starts Here.',
      icon: Icons.local_hospital_rounded,
      features: const [
        AuthFeatureItem(
          icon: Icons.document_scanner_rounded,
          topLabel: 'Screen',
          bottomLabel: 'Your Skin Photo',
        ),
        AuthFeatureItem(
          icon: Icons.fact_check_rounded,
          topLabel: 'Complete',
          bottomLabel: 'Symptom Triage',
        ),
        AuthFeatureItem(
          icon: Icons.assignment_rounded,
          topLabel: 'View',
          bottomLabel: 'Your Records',
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String? title;
  final String message;

  const _Notice({
    super.key,
    required this.color,
    required this.icon,
    required this.message,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: fade(color, .08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: fade(color, .35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(
                      title!,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: color,
                        fontSize: 13.5,
                      ),
                    ),
                  Text(
                    message,
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small toggle row at the bottom of the login card: "Remember me for 7 days".
class _RememberMe extends StatelessWidget {
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _RememberMe({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      decoration: BoxDecoration(
        color: value ? p.primarySoft : p.inputBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: value ? fade(p.primary, .35) : p.line,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.devices_rounded,
            size: 20,
            color: value ? p.primary : p.muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Remember me for 7 days',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                Text(
                  'Only on your personal device',
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: enabled ? onChanged : null),
        ],
      ),
    );
  }
}
