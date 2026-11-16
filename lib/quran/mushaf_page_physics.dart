import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Applied through PageviewQuran.physics, never by adding a second named argument.
class QooutResponsivePagePhysics extends PageScrollPhysics {
  const QooutResponsivePagePhysics({super.parent});
  @override
  QooutResponsivePagePhysics applyTo(ScrollPhysics? ancestor) =>
      QooutResponsivePagePhysics(parent: buildParent(ancestor));
  @override
  double get minFlingDistance => 6.0;
  @override
  double get minFlingVelocity => 80.0;
  @override
  double? get dragStartDistanceMotionThreshold => 3.0;
  @override
  SpringDescription get spring => SpringDescription(mass: .6, stiffness: 500, damping: 35);
}
