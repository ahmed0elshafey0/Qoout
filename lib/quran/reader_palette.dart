import 'package:flutter/material.dart';

class QuranReaderPalette {
  const QuranReaderPalette(this.dark);
  final bool dark;
  Color get accent => dark ? const Color(0xFF00B8B8) : const Color(0xFF166A46);
  Color get toolbar => dark ? const Color(0xFF252527) : const Color(0xFFF5ECE3);
  Color get background =>
      dark ? const Color(0xFF19191B) : const Color(0xFFFFF9F1);
  Color get text => dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
  Color get marker => dark ? const Color(0xFF00B8B8) : const Color(0xFF533B2B);
  Color get metadataText =>
      dark ? const Color(0xFF00B8B8) : const Color(0xFF533B2B);
  Color get muted => text.withValues(alpha: .48);
  Color get card => dark ? const Color(0xFF252527) : const Color(0xFFFFFCF8);
}
