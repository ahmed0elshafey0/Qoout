import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Icons follow the active palette; SVG assets do not contain a fixed white background.
class QooutAyahIcon extends StatelessWidget {
  const QooutAyahIcon({super.key, required this.color, this.size = 26, this.filled = false});
  final Color color;
  final double size;
  final bool filled;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    filled ? 'assets/icons/ayah_quran_filled.svg' : 'assets/icons/ayah_quran.svg',
    width: size, height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

class QooutAllahNamesIcon extends StatelessWidget {
  const QooutAllahNamesIcon({super.key, required this.color, this.size = 26});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => QooutIslamIcon('allah', color: color, size: size);
}

/// A bundled Islamicons glyph tinted to the current Qoout palette.
class QooutIslamIcon extends StatelessWidget {
  const QooutIslamIcon(this.name, {super.key, required this.color, this.size = 24});

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/islamicons/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    excludeFromSemantics: true,
  );
}
