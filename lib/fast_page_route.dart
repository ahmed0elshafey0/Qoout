import 'package:flutter/material.dart';

/// A short, consistent route transition for Qoout.
/// 100 ms keeps navigation responsive while retaining a perceptible transition.
class FastPageRoute<T> extends MaterialPageRoute<T> {
  FastPageRoute({
    required super.builder,
    super.settings,
    super.maintainState,
    super.fullscreenDialog,
  });

  @override
  Duration get transitionDuration => const Duration(milliseconds: 280);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);
}
