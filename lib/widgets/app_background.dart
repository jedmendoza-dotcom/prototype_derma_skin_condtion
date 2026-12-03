import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Shared clinical canvas with optional full-bleed flat medical illustration
/// background (adapts smoothly to light and dark modes).
class AppBackground extends StatelessWidget {
  final Widget child;
  final String? asset;
  final double lightFade;
  final double darkFade;

  const AppBackground({
    super.key,
    required this.child,
    this.asset,
    this.lightFade = 0.08,
    this.darkFade = 0.84,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final img = asset;

    if (img == null || img.isEmpty) {
      return ColoredBox(color: p.bg, child: child);
    }

    return ColoredBox(
      color: dark ? p.bg : const Color(0xFFF0F4F9),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image.asset(
              img,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: dark
                      ? fade(p.bg, darkFade)
                      : fade(const Color(0xFFF4F8FC), lightFade),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
