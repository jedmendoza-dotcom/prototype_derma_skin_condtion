import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'app_background.dart';

class AuthFeatureItem {
  final IconData icon;
  final String topLabel;
  final String bottomLabel;

  const AuthFeatureItem({
    required this.icon,
    required this.topLabel,
    required this.bottomLabel,
  });
}

/// Portal auth layout with a full-bleed faded clinic background image,
/// left-side clinical crest + quick feature cards, and a crisp right-side
/// login/register card + portal footer bar.
class AuthLayout extends StatelessWidget {
  final Widget form;
  final bool panelOnLeft;
  final String asset;
  final String welcomeLabel;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> chips;
  final List<AuthFeatureItem> features;

  const AuthLayout({
    super.key,
    required this.form,
    required this.panelOnLeft,
    required this.asset,
    this.welcomeLabel = 'Welcome to',
    required this.title,
    required this.subtitle,
    required this.icon,
    this.chips = const [],
    this.features = const [],
  });

  @override
  Widget build(BuildContext context) {
    final topInset = barInset(context);
    final p = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;

    final resolvedFeatures = features.isNotEmpty
        ? features
        : [
            for (final c in chips.take(3))
              AuthFeatureItem(
                icon: Icons.verified_rounded,
                topLabel: 'Clinical',
                bottomLabel: c,
              ),
          ];

    return AppBackground(
      asset: asset,
      lightFade: 0.10,
      darkFade: 0.84,
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 900;
          final cardWidth = wide
              ? math.min(c.maxWidth - 48, 430.0)
              : math.min(c.maxWidth - 24, 480.0);

          final formCard = Container(
            width: cardWidth,
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 24 : 20,
              vertical: wide ? 22 : 20,
            ),
            decoration: BoxDecoration(
              color: dark ? fade(p.surface, .96) : fade(Colors.white, .96),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: dark ? p.line : fade(const Color(0xFFD6E3F0), .95),
              ),
              boxShadow: [
                BoxShadow(
                  color: fade(Colors.black, dark ? .38 : .10),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: form,
          );

          final heroBlock = _PortalHeroColumn(
            welcomeLabel: welcomeLabel,
            title: title,
            subtitle: subtitle,
            icon: icon,
            features: resolvedFeatures,
            compact: !wide,
          );

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 32 : 16,
                  topInset + (wide ? 20 : 16),
                  wide ? 32 : 16,
                  wide ? 18 : 20,
                ),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: panelOnLeft
                                  ? [
                                      Expanded(child: heroBlock),
                                      const SizedBox(width: 40),
                                      formCard,
                                    ]
                                  : [
                                      formCard,
                                      const SizedBox(width: 40),
                                      Expanded(child: heroBlock),
                                    ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                heroBlock,
                                const SizedBox(height: 22),
                                formCard,
                              ],
                            ),
                    ),
                  ),
                ),
              ),
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _PortalAuthFooter(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PortalHeroColumn extends StatelessWidget {
  final String welcomeLabel;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<AuthFeatureItem> features;
  final bool compact;

  const _PortalHeroColumn({
    required this.welcomeLabel,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.features,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = dark ? Colors.white : const Color(0xFF0B2F52);
    final subColor = dark ? const Color(0xFFD0D9E4) : const Color(0xFF2D4359);

    return Column(
      crossAxisAlignment:
          compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _ClinicalCrestBadge(icon: icon, compact: compact),
        SizedBox(height: compact ? 12 : 20),
        Text(
          welcomeLabel,
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            fontSize: compact ? 16 : 21,
            fontWeight: FontWeight.w500,
            color: titleColor,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          title,
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            fontSize: compact ? 24 : 34,
            fontWeight: FontWeight.w800,
            height: 1.15,
            letterSpacing: -0.6,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            fontSize: compact ? 14 : 16,
            fontWeight: FontWeight.w500,
            height: 1.45,
            color: subColor,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: 44,
          height: 3.5,
          decoration: BoxDecoration(
            color: const Color(0xFFF59E0B),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        if (features.isNotEmpty) ...[
          SizedBox(height: compact ? 16 : 22),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: compact ? WrapAlignment.center : WrapAlignment.start,
            children: [
              for (final item in features)
                _HeroFeatureTile(item: item, dark: dark, accent: p.primary),
            ],
          ),
        ],
      ],
    );
  }
}

class _ClinicalCrestBadge extends StatelessWidget {
  final IconData icon;
  final bool compact;

  const _ClinicalCrestBadge({required this.icon, required this.compact});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: dark ? fade(Colors.white, .22) : fade(const Color(0xFF0E294B), .18),
            ),
            boxShadow: [
              BoxShadow(
                color: fade(const Color(0xFF072340), .22),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.asset(
            'assets/images/logo_banner.png',
            height: compact ? 56 : 72,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: const Color(0xFF0E294B),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: compact ? 24 : 30),
                  const SizedBox(width: 10),
                  const Text(
                    'DERMASCREEN',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroFeatureTile extends StatelessWidget {
  final AuthFeatureItem item;
  final bool dark;
  final Color accent;

  const _HeroFeatureTile({
    required this.item,
    required this.dark,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF133356) : const Color(0xFF0B3B68);
    return Container(
      constraints: const BoxConstraints(minWidth: 165, maxWidth: 205),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fade(Colors.white, .14)),
        boxShadow: [
          BoxShadow(
            color: fade(const Color(0xFF072340), .24),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: fade(Colors.white, .16),
              shape: BoxShape.circle,
              border: Border.all(color: fade(Colors.white, .22)),
            ),
            child: Icon(item.icon, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.topLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fade(Colors.white, .85),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    height: 1.2,
                  ),
                ),
                Text(
                  item.bottomLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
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

class _PortalAuthFooter extends StatelessWidget {
  const _PortalAuthFooter();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
      color: dark ? const Color(0xFF09131F) : const Color(0xFF0B3B68),
      child: const Text(
        '© 2026 - DermaScreen Dermatology Screening Portal. All Rights Reserved.',
        textAlign: TextAlign.left,
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
