import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Hero-style branded loading screen shown while DermaScreen initializes,
/// styled after modern mobile/game splash screens with centerpiece emblem,
/// "DermaScreen" lockup, and bottom-pinned staged progress bar.
class SplashScreen extends StatefulWidget {
  final VoidCallback? onFinished;
  const SplashScreen({super.key, this.onFinished});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    _ctl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onFinished?.call();
      }
    });
    _ctl.forward();
  }

  late final Animation<double> _introFade = CurvedAnimation(
    parent: _ctl,
    curve: const Interval(0.0, 0.30, curve: Curves.easeOut),
  );

  late final Animation<double> _introScale = Tween<double>(begin: 0.88, end: 1.0)
      .animate(
        CurvedAnimation(
          parent: _ctl,
          curve: const Interval(0.0, 0.35, curve: Curves.easeOutBack),
        ),
      );

  late final Animation<double> _progress = CurvedAnimation(
    parent: _ctl,
    curve: const Interval(0.05, 0.90, curve: Curves.easeInOutCubic),
  );

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  String _stageText(double v) {
    if (v < 0.34) return 'Initializing DermaScreen Core...';
    if (v < 0.70) return 'Loading Skin Triage Engine...';
    if (v < 0.99) return 'Preparing Clinical Portal...';
    return 'Portal Ready';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Deep atmospheric backdrop with clinical blue spotlight.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFF061121),
                  Color(0xFF0F2744),
                  Color(0xFF133763),
                  Color(0xFF091B33),
                ],
                stops: [0.0, 0.38, 0.72, 1.0],
              ),
            ),
          ),
          // Ambient radial glow behind the center emblem.
          Center(
            child: Container(
              width: 340,
              height: 340,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF2563EB).withValues(alpha: 0.34),
                    const Color(0xFF1877F2).withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: AnimatedBuilder(
              animation: _ctl,
              builder: (context, _) {
                final v = _progress.value.clamp(0.0, 1.0);
                final pct = (v * 100).round();
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 24,
                  ),
                  child: Column(
                    children: [
                      // Top studio pill badge.
                      FadeTransition(
                        opacity: _introFade,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: const Color(0xFF60A5FA)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.health_and_safety_rounded,
                                color: Color(0xFF60A5FA),
                                size: 15,
                              ),
                              SizedBox(width: 7),
                              Text(
                                'AI-ASSISTED SKIN TRIAGE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Centerpiece hero emblem + sweeping scan halo + DermaScreen logo.
                      FadeTransition(
                        opacity: _introFade,
                        child: ScaleTransition(
                          scale: _introScale,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 154,
                                height: 154,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Transform.rotate(
                                      angle: _ctl.value * math.pi * 2.5,
                                      child: CustomPaint(
                                        size: const Size(154, 154),
                                        painter: _ScanHaloPainter(),
                                      ),
                                    ),
                                    Container(
                                      width: 112,
                                      height: 112,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(28),
                                        border: Border.all(
                                          color: const Color(0xFF93C5FD)
                                              .withValues(alpha: 0.55),
                                          width: 2,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF1877F2)
                                                .withValues(alpha: 0.55),
                                            blurRadius: 30,
                                            spreadRadius: 2,
                                          ),
                                        ],
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: Image.asset(
                                        'assets/images/app_icon.png',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(
                                          color: const Color(0xFF1877F2),
                                          child: const Icon(
                                            Icons.local_hospital_rounded,
                                            color: Colors.white,
                                            size: 56,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 22),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0A1D36)
                                      .withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.35),
                                      blurRadius: 20,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Image.asset(
                                  'assets/images/logo_banner.png',
                                  height: 62,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const Text(
                                    'DermaScreen',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Bottom-pinned game/app-style loading progress bar.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    _stageText(v),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '$pct%',
                                  style: const TextStyle(
                                    color: Color(0xFF93C5FD),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Container(
                              height: 12,
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.38),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFF60A5FA)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final w = constraints.maxWidth * v;
                                  return Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      width: math.max(w, v > 0 ? 10 : 0),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(999),
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFF1D4ED8),
                                            Color(0xFF3B82F6),
                                            Color(0xFF60A5FA),
                                          ],
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF60A5FA)
                                                .withValues(alpha: 0.65),
                                            blurRadius: 10,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'DERMASCREEN CLINICAL PORTAL · v1.0',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.56),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

class _ScanHaloPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final basePaint = Paint()
      ..color = const Color(0xFF60A5FA).withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius, basePaint);

    final arcPaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0x0060A5FA),
          Color(0xFF60A5FA),
          Color(0xFFFFFFFF),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 0.85,
      false,
      arcPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi / 2,
      math.pi * 0.55,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
