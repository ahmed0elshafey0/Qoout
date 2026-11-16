import 'package:flutter/material.dart';

SwitchThemeData cleanSwitchTheme(Color accent) => SwitchThemeData(
  thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled)
      ? Colors.white.withValues(alpha: .6) : Colors.white),
  trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected)
      ? accent.withValues(alpha: states.contains(WidgetState.disabled) ? .4 : 1)
      : const Color(0xFF858B8A)),
  trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
  overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  thumbIcon: const WidgetStatePropertyAll(null),
);
