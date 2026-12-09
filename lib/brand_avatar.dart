import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'app_palette.dart';

class QooutLogo extends StatelessWidget {
  const QooutLogo({
    super.key,
    this.size = 52,
    this.circular = false,
    this.homeHeader = false,
    this.useAccentBackground = false,
  });
  final double size;
  final bool circular;
  final bool homeHeader;
  final bool useAccentBackground;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: appPalette,
    builder: (context, _) => Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * .15),
      decoration: BoxDecoration(
        color: useAccentBackground
            ? appPalette.homeLogoBackground
            : homeHeader
            ? (appPalette.cyan
                  ? const Color(0xFF006E6F)
                  : const Color(0xFF166A46))
            : (appPalette.dark ? Colors.black : const Color(0xFF166A46)),
        shape: circular ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circular ? null : BorderRadius.circular(size * .23),
      ),
      child: SvgPicture.asset(
        'assets/branding/qoout_logo.svg',
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(
          !useAccentBackground && !homeHeader && (appPalette.dark || appPalette.accentOverride != null)
              ? appPalette.icon
              : Colors.white,
          BlendMode.srcIn,
        ),
      ),
    ),
  );
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, this.size = 52});
  final double size;
  @override
  Widget build(BuildContext context) =>
      QooutLogo(size: size, circular: true, useAccentBackground: true);
}
