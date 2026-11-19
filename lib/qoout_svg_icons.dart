import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Icons follow the active palette; SVG assets do not contain a fixed white background.
class QooutAyahIcon extends StatelessWidget {
  const QooutAyahIcon({super.key, required this.color, this.size = 26});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/ayah_quran.svg',
    width: size, height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

class QooutAllahNamesIcon extends StatelessWidget {
  const QooutAllahNamesIcon({super.key, required this.color, this.size = 26});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/allah_names.svg',
    width: size, height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}
