import 'package:flutter/material.dart';

class QuranReaderPalette {
  const QuranReaderPalette(this.dark, {this.blackBackground = false});
  final bool dark;
  final bool blackBackground;
  Color get accent => dark ? const Color(0xFF00B8B8) : const Color(0xFF166A46);
  Color get toolbar => dark ? const Color(0xFF252527) : const Color(0xFFF5ECE3);
  static const darkBackground = Color(0xFF19191B);
  Color get background => dark
      ? (blackBackground ? Colors.black : darkBackground)
      : const Color(0xFFFFF9F1);
  Color get text => dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
  Color get marker => dark ? const Color(0xFF00B8B8) : const Color(0xFF533B2B);
  Color get metadataText =>
      dark ? const Color(0xFF00B8B8) : const Color(0xFF533B2B);
  Color get muted => text.withValues(alpha: .48);
  Color get card => dark ? const Color(0xFF252527) : const Color(0xFFFFFCF8);
}
