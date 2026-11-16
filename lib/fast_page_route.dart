import 'package:flutter/material.dart';

/// A short, consistent route transition for Qoout.
/// 100 ms keeps navigation responsive while retaining a perceptible transition.
class FastPageRoute<T> extends MaterialPageRoute<T> {
  FastPageRoute({
    required WidgetBuilder builder,
    RouteSettings? settings,
    bool maintainState = true,
    bool fullscreenDialog = false,
  }) : super(
          builder: builder,
          settings: settings,
          maintainState: maintainState,
          fullscreenDialog: fullscreenDialog,
        );

  @override
  Duration get transitionDuration => const Duration(milliseconds: 280);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);
}
