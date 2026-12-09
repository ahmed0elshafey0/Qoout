import 'package:flutter/material.dart';

/// Applied through PageviewQuran.physics, never by adding a second named argument.
class QooutResponsivePagePhysics extends PageScrollPhysics {
  const QooutResponsivePagePhysics({super.parent, this.landscape = false});

  final bool landscape;
  @override
  QooutResponsivePagePhysics applyTo(ScrollPhysics? ancestor) =>
      QooutResponsivePagePhysics(
        parent: buildParent(ancestor),
        landscape: landscape,
      );
  @override
  double get minFlingDistance => 6.0;
  @override
  double get minFlingVelocity => 80.0;
  @override
  double? get dragStartDistanceMotionThreshold => 3.0;
  @override
  SpringDescription get spring => landscape
      ? SpringDescription(mass: .8, stiffness: 160, damping: 23)
      : SpringDescription(mass: .6, stiffness: 500, damping: 35);
}
