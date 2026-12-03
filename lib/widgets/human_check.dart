import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../core/theme.dart';

/// Server-backed (with offline/test fallback) distorted text CAPTCHA.
/// When [baseUrl] is supplied, fetches a Pillow-rendered PNG + signed
/// `challenge_token` from `GET $baseUrl/auth/captcha` and reports both the
/// verification boolean (`onChanged`) and `(token, answer)` (`onChallengeChanged`).
class HumanCheck extends StatefulWidget {
  final ValueChanged<bool> onChanged;
  final void Function(String? token, String answer)? onChallengeChanged;
  final String? baseUrl;
  final bool hasError;
  final bool enabled;

  const HumanCheck({
    super.key,
    required this.onChanged,
    this.onChallengeChanged,
    this.baseUrl,
    this.hasError = false,
    this.enabled = true,
  });

  @override
  State<HumanCheck> createState() => _HumanCheckState();
}

class _CaptchaGlyph {
  final String char;
  final double dy;
  final double angle;
  const _CaptchaGlyph(this.char, this.dy, this.angle);
}

class _NoiseLine {
  final Offset start;
  final Offset end;
  final Color color;
  const _NoiseLine(this.start, this.end, this.color);
}

class _HumanCheckState extends State<HumanCheck> {
  static const _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz';
  static const _codeLength = 5;

  final _rng = Random.secure();
  final _ctrl = TextEditingController();

  late String _code;
  late List<_CaptchaGlyph> _glyphs;
  late List<_NoiseLine> _lines;

  Uint8List? _serverPng;
  String? _serverToken;
  bool _loadingServer = false;
  bool _matched = false;

  @override
  void initState() {
    super.initState();
    _generateLocal();
    if (widget.baseUrl != null) {
      _loadServerCaptcha();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _generateLocal() {
    final chars = List.generate(
      _codeLength,
      (_) => _alphabet[_rng.nextInt(_alphabet.length)],
    );
    _code = chars.join();
    _glyphs = [
      for (final ch in chars)
        _CaptchaGlyph(
          ch,
          (_rng.nextDouble() - 0.5) * 10,
          (_rng.nextDouble() - 0.5) * 0.28,
        ),
    ];

    const lineColors = [
      Color(0xFF4A934A),
      Color(0xFF8C6D53),
      Color(0xFF5D8AA8),
    ];
    _lines = [
      for (var i = 0; i < 4; i++)
        _NoiseLine(
          Offset(_rng.nextDouble() * 0.25, 0.15 + _rng.nextDouble() * 0.7),
          Offset(0.75 + _rng.nextDouble() * 0.25, 0.15 + _rng.nextDouble() * 0.7),
          lineColors[i % lineColors.length],
        ),
    ];
  }

  Future<void> _loadServerCaptcha() async {
    final base = widget.baseUrl;
    if (base == null) return;
    setState(() => _loadingServer = true);
    try {
      final res = await http
          .get(Uri.parse('$base/auth/captcha'))
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final token = data['challenge_token'] as String?;
        final imgB64 = data['image_base64'] as String?;
        if (token != null && imgB64 != null) {
          setState(() {
            _serverToken = token;
            _serverPng = base64Decode(imgB64);
            _loadingServer = false;
          });
          widget.onChallengeChanged?.call(_serverToken, _ctrl.text.trim());
          return;
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _serverToken = null;
      _serverPng = null;
      _loadingServer = false;
    });
  }

  void _refresh() {
    if (!widget.enabled) return;
    _ctrl.clear();
    setState(() {
      _generateLocal();
      if (_matched) {
        _matched = false;
        widget.onChanged(false);
      }
    });
    widget.onChallengeChanged?.call(_serverToken, '');
    if (widget.baseUrl != null) {
      _loadServerCaptcha();
    }
  }

  void _onInputChanged(String value) {
    final trimmed = value.trim();
    final next = _serverToken != null
        ? trimmed.length == _codeLength
        : trimmed.toLowerCase() == _code.toLowerCase();
    widget.onChallengeChanged?.call(_serverToken, trimmed);
    setState(() {
      if (next != _matched) {
        _matched = next;
        widget.onChanged(next);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final typed = _ctrl.text.trim();
    final isServer = _serverToken != null && _serverPng != null;
    final wrongFull = !isServer && typed.length >= _codeLength && !_matched;
    final showRedBorder = (widget.hasError || wrongFull) && !_matched;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Type the characters shown',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: p.ink,
                ),
              ),
              TextSpan(
                text: '*',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: p.danger,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              width: 210,
              height: 54,
              decoration: BoxDecoration(
                color: p.captchaBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _matched
                      ? p.success
                      : (showRedBorder ? p.danger : p.line),
                  width: _matched || showRedBorder ? 1.5 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: Semantics(
                  label: 'Verification characters image',
                  child: _loadingServer
                      ? const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : isServer
                          ? Image.memory(_serverPng!, fit: BoxFit.cover)
                          : CustomPaint(
                              painter: _CaptchaPainter(
                                glyphs: _glyphs,
                                lines: _lines,
                                inkColor: p.captchaInk,
                              ),
                            ),
                ),
              ),
            ),
            FilledButton(
              onPressed: widget.enabled ? _refresh : null,
              style: FilledButton.styleFrom(
                backgroundColor: p.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(92, 44),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'Refresh',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _ctrl,
          enabled: widget.enabled,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(_codeLength),
          ],
          onChanged: _onInputChanged,
          decoration: InputDecoration(
            hintText: 'Enter the $_codeLength characters above',
            prefixIcon: const Icon(Icons.security_rounded, size: 20),
            suffixIcon: _matched
                ? Icon(Icons.check_circle_rounded, color: p.success)
                : (wrongFull
                    ? Icon(Icons.cancel_rounded, color: p.danger)
                    : null),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: _matched
                    ? p.success
                    : (showRedBorder ? p.danger : p.line),
                width: _matched || showRedBorder ? 1.5 : 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: _matched
                    ? p.success
                    : (showRedBorder ? p.danger : p.primary),
                width: 1.6,
              ),
            ),
          ),
        ),
        if (wrongFull)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Characters do not match. Try again or tap Refresh.',
              style: TextStyle(color: p.danger, fontSize: 12.5),
            ),
          )
        else if (_matched && !isServer)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Characters verified.',
              style: TextStyle(
                color: p.success,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class _CaptchaPainter extends CustomPainter {
  final List<_CaptchaGlyph> glyphs;
  final List<_NoiseLine> lines;
  final Color inkColor;

  const _CaptchaPainter({
    required this.glyphs,
    required this.lines,
    required this.inkColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / (glyphs.length + 1);

    for (var i = 0; i < glyphs.length; i++) {
      final g = glyphs[i];
      final tp = TextPainter(
        text: TextSpan(
          text: g.char,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 25,
            fontWeight: FontWeight.w800,
            color: inkColor,
            letterSpacing: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final cx = step * (i + 1);
      final cy = size.height / 2 + g.dy;

      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(g.angle);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }

    for (final line in lines) {
      final p = Paint()
        ..color = line.color
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(line.start.dx * size.width, line.start.dy * size.height),
        Offset(line.end.dx * size.width, line.end.dy * size.height),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CaptchaPainter oldDelegate) =>
      oldDelegate.glyphs != glyphs ||
      oldDelegate.lines != lines ||
      oldDelegate.inkColor != inkColor;
}
