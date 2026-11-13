import 'package:flutter/material.dart';

/// Fixed Qoout brand mark used in the Home header.
/// Personal profile photos and names are intentionally not part of the app.
class ProfileAvatar extends StatelessWidget {
  final double size;
  const ProfileAvatar({super.key, this.size = 52});

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Image.asset(
          'assets/branding/qoout_profile_default.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          cacheWidth: (size * 3).round(),
          cacheHeight: (size * 3).round(),
          errorBuilder: (_, __, ___) => Icon(
            Icons.self_improvement_rounded,
            color: Colors.white,
            size: size * .58,
          ),
        ),
      ),
    );
  }
}
