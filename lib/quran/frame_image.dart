import 'package:flutter/material.dart';

/// Tint at render time: the supplied PNGs remain byte-for-byte unchanged.
/// In dark mode light paper becomes transparent; dark ornament strokes become grey.
class QuranFrameImage extends StatelessWidget {
  const QuranFrameImage({super.key, required this.name, required this.dark});
  final String name;
  final bool dark;
  static const darkFilter = ColorFilter.matrix([
    0,0,0,0,72,
    0,0,0,0,72,
    0,0,0,0,74,
    -2,-2,-2,4.9,0,
  ]);
  @override
  Widget build(BuildContext context) {
    final frame = Image.asset('assets/quran_frames/$name', fit: BoxFit.fill);
    return dark ? ColorFiltered(colorFilter: darkFilter, child: frame) : frame;
  }
}
