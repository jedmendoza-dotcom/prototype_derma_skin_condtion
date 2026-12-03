import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/validators.dart';
import '../services/auth_service.dart';
import '../widgets/auth_layout.dart';
import '../widgets/human_check.dart';
import '../widgets/password_field.dart';

class RegisterPage extends StatefulWidget {
  final ValueChanged<int> onNavigate;

  const RegisterPage({
    super.key,
    required this.onNavigate,
  });

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _middle = TextEditingController();
  final _contact = TextEditingController();
  final _age = TextEditingController();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _otp = TextEditingController();
  final _auth = AuthService();

  bool _human = false;
  bool _humanError = false;
  String? _captchaToken;
  String _captchaAnswer = '';
  int _captchaResetTick = 0;
  bool _consent = false;
  bool _consentError = false;
  bool _loading = false;
  bool _otpStep = false;
  bool _done = false;
  String? _error;
  String? _info;
  String? _maskedEmail;
  String? _devCode;
  int _cooldown = 0;
  int _resendsLeft = 3;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    for (final c in [
      _first,
      _last,
      _middle,
      _contact,
      _age,
      _email,
      _username,
      _password,
      _confirm,
      _otp,
    ]) {
      c.dispose();
    }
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

  Future<void> _submit() async {
    final formOk = _formKey.currentState!.validate();
    setState(() {
      _humanError = !_human;
      _consentError = !_consent;
    });
    if (!formOk || !_human || !_consent) return;

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    if (AuthService.useMock) {
      final res = await _auth.register(
        RegisterData(
          firstName: _first.text.trim(),
          lastName: _last.text.trim(),
          middleName: _middle.text.trim(),
          contact: _contact.text.replaceAll(RegExp(r'[\s-]'), ''),
          age: int.parse(_age.text.trim()),
          email: _email.text.trim().toLowerCase(),
          username: _username.text.trim(),
          password: _password.text,
          consent: _consent,
        ),
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (res.ok) {
          _done = true;
        } else {
          _error = res.message;
        }
      });
      return;
    }

    // Request Gmail OTP before creating the account.
    final otpRes = await _auth.requestRegisterOtp(
      email: _email.text.trim().toLowerCase(),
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
      if (otpRes.ok) {
        _otpStep = true;
        _maskedEmail = otpRes.maskedEmail ?? _email.text.trim();
        _resendsLeft = otpRes.resendsLeft;
        _devCode = otpRes.devCode;
        _info = 'Enter the 6-digit verification code sent to $_maskedEmail.';
      } else {
        _error = otpRes.message;
      }
    });
    if (otpRes.ok) _startCooldown(otpRes.cooldownSeconds);
  }

  Future<void> _resendOtp() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });
    final otpRes = await _auth.requestRegisterOtp(
      email: _email.text.trim().toLowerCase(),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (otpRes.ok) {
        _resendsLeft = otpRes.resendsLeft;
        _devCode = otpRes.devCode;
        _info = 'A new 6-digit code was sent to ${_maskedEmail ?? _email.text.trim()}.';
      } else {
        _error = otpRes.message;
      }
    });
    if (otpRes.ok) _startCooldown(otpRes.cooldownSeconds);
  }

  Future<void> _verifyAndCreate() async {
    final code = _otp.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit Gmail OTP code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    final email = _email.text.trim().toLowerCase();
    final ver = await _auth.verifyRegisterOtp(email: email, code: code);
    if (!mounted) return;
    if (!ver.ok || (ver.token ?? '').isEmpty) {
      setState(() {
        _loading = false;
        _error = ver.message;
      });
      return;
    }

    final res = await _auth.register(
      RegisterData(
        firstName: _first.text.trim(),
        lastName: _last.text.trim(),
        middleName: _middle.text.trim(),
        contact: _contact.text.replaceAll(RegExp(r'[\s-]'), ''),
        age: int.parse(_age.text.trim()),
        email: email,
        username: _username.text.trim(),
        password: _password.text,
        consent: _consent,
        otpToken: ver.token,
      ),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.ok) {
        _done = true;
      } else {
        _error = res.message;
      }
    });
  }

  Widget _nameField(
    TextEditingController c,
    String label, {
    bool required = true,
  }) {
    return TextFormField(
      controller: c,
      enabled: !_loading,
      textInputAction: TextInputAction.next,
      textCapitalization: TextCapitalization.words,
      autocorrect: false,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r"[A-Za-zÀ-ÿ .'\-]")),
        LengthLimitingTextInputFormatter(40),
      ],
      decoration: InputDecoration(
        labelText: required ? label : '$label (optional)',
      ),
      validator: (v) => Validators.name(v, label: label, required: required),
    );
  }

  Widget _formBody() {
    final p = AppColors.of(context);
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Create Patient Account',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Quick, private, and ready for skin screening.',
            style: TextStyle(color: p.muted, fontSize: 13.5),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1),
          ),
          _Pair(
            left: _nameField(_first, 'First name'),
            right: _nameField(_last, 'Last name'),
          ),
          const SizedBox(height: 12),
          _Pair(
            left: _nameField(_middle, 'Middle name', required: false),
            right: TextFormField(
              controller: _age,
              enabled: !_loading,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(3),
              ],
              decoration: const InputDecoration(labelText: 'Age'),
              validator: Validators.age,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _contact,
            enabled: !_loading,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')),
              LengthLimitingTextInputFormatter(16),
            ],
            decoration: const InputDecoration(
              labelText: 'Contact number',
              hintText: '09XX XXX XXXX',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
            validator: Validators.contact,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _email,
            enabled: !_loading,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Gmail address (for OTP verification)',
              hintText: 'you@gmail.com',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: Validators.email,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _username,
            enabled: !_loading,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_]')),
              LengthLimitingTextInputFormatter(20),
            ],
            decoration: const InputDecoration(
              labelText: 'Username',
              prefixIcon: Icon(Icons.alternate_email_rounded),
            ),
            validator: Validators.username,
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _password,
            label: 'Password',
            enabled: !_loading,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
            validator: Validators.password,
          ),
          PasswordStrengthMeter(password: _password.text),
          const SizedBox(height: 12),
          PasswordField(
            controller: _confirm,
            label: 'Confirm password',
            enabled: !_loading,
            textInputAction: TextInputAction.done,
            validator: (v) => Validators.confirm(v, _password.text),
          ),
          const SizedBox(height: 14),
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
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 4),
              child: Text(
                'Please type the matching characters shown above',
                style: TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ),
          const SizedBox(height: 10),
          _Consent(
            value: _consent,
            hasError: _consentError,
            onChanged: (v) => setState(() {
              _consent = v;
              if (v) _consentError = false;
            }),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            alignment: Alignment.topCenter,
            child: _error == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: fade(AppColors.danger, .08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: fade(AppColors.danger, .35)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.danger,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loading ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.greenAction,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
            ),
            child: _loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.6,
                      color: Colors.white,
                    ),
                  )
                : const Text('Create Account'),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Already have an account?',
                style: TextStyle(color: p.muted),
              ),
              TextButton(
                onPressed: () => widget.onNavigate(1),
                child: const Text(
                  'Sign in',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _otpBody() {
    final p = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Verify Your Gmail',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Before your account is created, enter the 6-digit code sent to ${_maskedEmail ?? _email.text.trim()}.',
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
            prefixIcon: Icon(Icons.mark_email_read_outlined),
          ),
        ),
        if (_info != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: fade(p.success, 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: fade(p.success, 0.35)),
            ),
            child: Text(_info!, style: const TextStyle(fontSize: 13)),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: fade(AppColors.danger, 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: fade(AppColors.danger, 0.35)),
            ),
            child: Text(_error!, style: const TextStyle(fontSize: 13)),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _loading ? null : _verifyAndCreate,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.greenAction,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 48),
          ),
          child: Text(_loading ? 'Verifying...' : 'Verify OTP & Create Account'),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            OutlinedButton(
              onPressed: (_loading || _cooldown > 0 || _resendsLeft <= 0)
                  ? null
                  : _resendOtp,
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
        const SizedBox(height: 8),
        TextButton(
          onPressed: _loading
              ? null
              : () => setState(() {
                    _otpStep = false;
                    _error = null;
                    _info = null;
                    _otp.clear();
                  }),
          child: const Text('Back to registration details'),
        ),
      ],
    );
  }

  Widget _success() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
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
              child: const Icon(
                Icons.check_rounded,
                size: 40,
                color: AppColors.success,
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Patient Account Ready',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            'Welcome, ${_first.text.trim()}. Sign in to start your skin screening '
            'and manage your medical records.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 14.5, height: 1.5),
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: () => widget.onNavigate(1),
            child: const Text('Continue to Sign In'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      form: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: _done
            ? KeyedSubtree(key: const ValueKey('done'), child: _success())
            : (_otpStep
                ? KeyedSubtree(key: const ValueKey('otp'), child: _otpBody())
                : KeyedSubtree(key: const ValueKey('form'), child: _formBody())),
      ),
      panelOnLeft: false,
      asset: 'assets/images/bg_register.png',
      welcomeLabel: 'Join the',
      title: 'DermaScreen Care Network',
      subtitle: 'Create your patient profile for fast, private skin screening.',
      icon: Icons.medical_information_rounded,
      features: const [
        AuthFeatureItem(
          icon: Icons.photo_camera_front_rounded,
          topLabel: 'Photo',
          bottomLabel: 'Quality Check',
        ),
        AuthFeatureItem(
          icon: Icons.medical_information_rounded,
          topLabel: 'Guided',
          bottomLabel: 'Symptom Intake',
        ),
        AuthFeatureItem(
          icon: Icons.verified_user_rounded,
          topLabel: 'Private',
          bottomLabel: 'Patient Records',
        ),
      ],
    );
  }
}

/// Two fields side by side, stacked on very narrow screens.
class _Pair extends StatelessWidget {
  final Widget left;
  final Widget right;
  const _Pair({required this.left, required this.right});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 380) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, const SizedBox(height: 12), right],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 10),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

class _Consent extends StatelessWidget {
  final bool value;
  final bool hasError;
  final ValueChanged<bool> onChanged;

  const _Consent({
    required this.value,
    required this.hasError,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onChanged(!value),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
              ),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(
                    'I agree to the collection and processing of my personal '
                    'data in line with the Data Privacy Act of 2012 (RA 10173).',
                    style: TextStyle(fontSize: 13, height: 1.45),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasError)
          const Padding(
            padding: EdgeInsets.only(left: 12),
            child: Text(
              'Please accept to continue',
              style: TextStyle(color: AppColors.danger, fontSize: 12.5),
            ),
          ),
      ],
    );
  }
}
