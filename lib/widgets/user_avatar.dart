import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/auth_service.dart';

/// Displays the signed-in user's uploaded profile photo when available, or
/// falls back to a crisp initial avatar matching Facebook-style UI chrome.
class UserAvatar extends StatelessWidget {
  final String? username;
  final double radius;
  final bool showOnlineDot;
  final bool showCameraBadge;
  final VoidCallback? onTap;

  const UserAvatar({
    super.key,
    required this.username,
    this.radius = 20,
    this.showOnlineDot = false,
    this.showCameraBadge = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppColors.of(context);
    final signedIn = (username ?? '').isNotEmpty;

    return ValueListenableBuilder<Uint8List?>(
      valueListenable: AuthService.avatarNotifier,
      builder: (context, bytes, _) {
        final hasBytes = signedIn && bytes != null && bytes.isNotEmpty;
        final Widget circle = CircleAvatar(
          radius: radius,
          backgroundColor: p.primary,
          backgroundImage: hasBytes ? MemoryImage(bytes) : null,
          child: hasBytes
              ? null
              : (signedIn
                  ? Text(
                      username![0].toUpperCase(),
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: radius * 0.85,
                      ),
                    )
                  : Icon(
                      Icons.person_outline_rounded,
                      color: Colors.white,
                      size: radius * 1.05,
                    )),
        );

        final Widget content = Stack(
          clipBehavior: Clip.none,
          children: [
            circle,
            if (showOnlineDot && signedIn)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: radius * 0.65,
                  height: radius * 0.65,
                  decoration: BoxDecoration(
                    color: p.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.surface, width: 1.5),
                  ),
                ),
              ),
            if (showCameraBadge && signedIn)
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: radius * 0.78,
                  height: radius * 0.78,
                  decoration: BoxDecoration(
                    color: p.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.line),
                    boxShadow: [
                      BoxShadow(
                        color: fade(Colors.black, 0.16),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.camera_alt_rounded,
                    size: radius * 0.44,
                    color: p.ink,
                  ),
                ),
              ),
          ],
        );

        if (onTap == null) return content;
        return InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: content,
        );
      },
    );
  }
}
