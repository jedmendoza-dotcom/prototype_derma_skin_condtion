import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/validators.dart';
import '../services/auth_service.dart';
import '../widgets/auth_layout.dart';
import '../widgets/human_check.dart';
import '../widgets/password_field.dart';

/// 3-step account recovery modeled after bruteforce_lab:
/// 1) Username lookup + CAPTCHA -> displays account & masked Gmail
/// 2) 6-digit Gmail OTP verification (with 60s resend cooldown)
/// 3) Change password (only unlocked after server verifies Gmail OTP)
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _lookupKey = GlobalKey<FormState>();
  final _pwKey = GlobalKey<FormState>();

  final _username = TextEditingController();
  final _otp = TextEditingController();
  final _newPw = TextEditingController();
  final _confirmPw = TextEditingController();
  final _auth = AuthService();

  bool _human = false;
  bool _humanError = false;
  String? _captchaToken;
  String _captchaAnswer = '';
  int _captchaResetTick = 0;

  int _step = 0; // 0 lookup, 1 verify otp, 2 change password, 3 done
  bool _loading = false;
  String? _error;
  String? _info;

  ForgotLookupResult? _foundUser;
  String? _maskedEmail;
  String? _devCode;
  String? _resetToken;
  int _cooldown = 0;
  int _resendsLeft = 3;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _username.dispose();
    _otp.dispose();
    _newPw.dispose();
    _confirmPw.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = seconds);
    if (seconds <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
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

  Future<void> _lookupAccount() async {
    final formOk = _lookupKey.currentState!.validate();
    setState(() => _humanError = !_human);
    if (!formOk || !_human) return;

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
      _foundUser = null;
    });

    final res = await _auth.forgotLookup(
      username: _username.text.trim(),
      captchaToken: _captchaToken,
      captchaAnswer: _captchaAnswer,
    );
    if (!mounted) return;

    setState(() {
      _loading = false;
      _human = false;
      _captchaToken = null;
      _captchaAnswer = '';
      _captchaResetTick++;
      if (!res.ok) {
        _error = res.message;
      } else if (!res.found) {
        _error = res.message;
      } else {
        _foundUser = res;
        _maskedEmail = res.maskedEmail;
      }
    });
  }

  Future<void> _sendOtp() async {
    final uname = _foundUser?.username ?? _username.text.trim();
    if (uname.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    final res = await _auth.forgotRequestOtp(username: uname);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.ok) {
        _step = 1;
        _maskedEmail = res.maskedEmail ?? _maskedEmail;
        _resendsLeft = res.resendsLeft;
        _devCode = res.devCode;
        _info = '6-digit verification code sent to ${_maskedEmail ?? 'your Gmail'}.';
      } else {
        _error = res.message;
      }
    });
    if (res.ok) _startCooldown(res.cooldownSeconds);
  }

  Future<void> _verifyOtp() async {
    final code = _otp.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit verification code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    final res = await _auth.forgotVerifyOtp(
      username: _foundUser?.username ?? _username.text.trim(),
      code: code,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.ok && (res.token ?? '').isNotEmpty) {
        _resetToken = res.token;
        _step = 2;
        _devCode = null;
        _info = 'Gmail verified! You can now set a new password.';
      } else {
        _error = res.message;
      }
    });
  }

  Future<void> _resetPassword() async {
    if (!(_pwKey.currentState?.validate() ?? false)) return;
    final token = _resetToken;
    if (token == null) {
      setState(() => _error = 'Please verify your Gmail OTP first.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    final err = await _auth.forgotResetPassword(
      username: _foundUser?.username ?? _username.text.trim(),
      resetToken: token,
      newPassword: _newPw.text,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (err == null) {
        _step = 3;
      } else {
        _error = err;
      }
    });
  }

  Widget _noticeBox(String text, {required bool isError}) {
    final p = AppColors.of(context);
    final color = isError ? AppColors.danger : p.success;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fade(color, 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fade(color, 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: color,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4)),
          ),
        ],
      ),
    );
  }

  Widget _step0Lookup() {
    final p = AppColors.of(context);
    return Form(
      key: _lookupKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Forgot Password',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Enter your username to find your account and verify via Gmail OTP.',
            style: TextStyle(color: p.muted, fontSize: 13.5),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _username,
            enabled: !_loading,
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.person_search_rounded),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter your username' : null,
          ),
          const SizedBox(height: 12),
          HumanCheck(
            key: ValueKey(_captchaResetTick),
            baseUrl: AuthService.useMock ? null : AuthService.baseUrl,
            hasError: _humanError,
            enabled: !_loading,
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
          if (_error != null) _noticeBox(_error!, isError: true),
          if (_foundUser != null && _foundUser!.found) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: p.primarySoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: fade(p.primary, 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: p.primary,
                        child: Text(
                          _foundUser!.username.isEmpty
                              ? '?'
                              : _foundUser!.username[0].toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _foundUser!.displayName ?? _foundUser!.username,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              '@${_foundUser!.username}',
                              style: TextStyle(color: p.muted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.verified_user_rounded, color: p.primary),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _foundUser!.hasEmail
                        ? 'Recovery Gmail: ${_foundUser!.maskedEmail}'
                        : _foundUser!.message,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  if (_foundUser!.hasEmail) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _loading ? null : _sendOtp,
                      icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                      label: Text(_loading ? 'Sending OTP...' : 'Send Gmail Verification Code'),
                    ),
                  ],
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _loading ? null : _lookupAccount,
              icon: const Icon(Icons.search_rounded, size: 18),
              label: Text(_loading ? 'Searching...' : 'Find Account'),
            ),
          ],
          const SizedBox(height: 10),
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
            child: const Text('Back to Sign In'),
          ),
        ],
      ),
    );
  }

  Widget _step1Otp() {
    final p = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Verify Gmail Code',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Enter the 6-digit code sent to ${_maskedEmail ?? 'your Gmail'} before changing your password.',
          style: TextStyle(color: p.muted, fontSize: 13.5, height: 1.45),
        ),
        if (_devCode != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Local preview OTP code: $_devCode',
              style: TextStyle(fontWeight: FontWeight.w700, color: p.primary),
            ),
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: _otp,
          enabled: !_loading,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: 8,
          ),
          decoration: const InputDecoration(
            labelText: '6-digit Gmail OTP',
            counterText: '',
            prefixIcon: Icon(Icons.pin_outlined),
          ),
        ),
        if (_info != null) _noticeBox(_info!, isError: false),
        if (_error != null) _noticeBox(_error!, isError: true),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _loading ? null : _verifyOtp,
          child: Text(_loading ? 'Verifying...' : 'Verify OTP & Continue'),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            OutlinedButton(
              onPressed: (_loading || _cooldown > 0 || _resendsLeft <= 0) ? null : _sendOtp,
              child: Text(
                _cooldown > 0 ? 'Resend OTP (${_cooldown}s)' : 'Resend OTP',
              ),
            ),
            Text(
              '$_resendsLeft resends left',
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _loading
              ? null
              : () => setState(() {
                    _step = 0;
                    _error = null;
                    _info = null;
                    _otp.clear();
                  }),
          child: const Text('Start over'),
        ),
      ],
    );
  }

  Widget _step2Password() {
    final p = AppColors.of(context);
    return Form(
      key: _pwKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Set New Password',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Gmail verified for @${_foundUser?.username ?? _username.text.trim()}. Choose a strong new password.',
            style: TextStyle(color: p.muted, fontSize: 13.5),
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _newPw,
            label: 'New password',
            enabled: !_loading,
            onChanged: (_) => setState(() {}),
            validator: Validators.password,
          ),
          PasswordStrengthMeter(password: _newPw.text),
          const SizedBox(height: 12),
          PasswordField(
            controller: _confirmPw,
            label: 'Confirm new password',
            enabled: !_loading,
            validator: (v) => Validators.confirm(v, _newPw.text),
          ),
          if (_info != null) _noticeBox(_info!, isError: false),
          if (_error != null) _noticeBox(_error!, isError: true),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loading ? null : _resetPassword,
            style: FilledButton.styleFrom(backgroundColor: AppColors.greenAction),
            child: Text(_loading ? 'Saving...' : 'Change Password'),
          ),
        ],
      ),
    );
  }

  Widget _step3Done() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: fade(AppColors.success, .12),
              ),
              child: const Icon(Icons.check_rounded, size: 40, color: AppColors.success),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Password Changed!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Your password has been updated and older sessions have been signed out for security.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Back to Sign In'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body = switch (_step) {
      1 => _step1Otp(),
      2 => _step2Password(),
      3 => _step3Done(),
      _ => _step0Lookup(),
    };
    return Scaffold(
      body: AuthLayout(
        form: body,
        panelOnLeft: true,
        asset: 'assets/images/bg_login.png',
        welcomeLabel: 'Account Recovery',
        title: 'DermaScreen Security',
        subtitle: 'Verify your registered Gmail with a 6-digit OTP before resetting your password.',
        icon: Icons.verified_user_rounded,
        features: const [
          AuthFeatureItem(
            icon: Icons.person_search_rounded,
            topLabel: 'Step 1',
            bottomLabel: 'Find Username',
          ),
          AuthFeatureItem(
            icon: Icons.mark_email_read_outlined,
            topLabel: 'Step 2',
            bottomLabel: 'Gmail 6-Digit OTP',
          ),
          AuthFeatureItem(
            icon: Icons.lock_reset_rounded,
            topLabel: 'Step 3',
            bottomLabel: 'New Password',
          ),
        ],
      ),
    );
  }
}
