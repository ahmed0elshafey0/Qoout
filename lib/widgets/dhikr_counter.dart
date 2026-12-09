import '../app_palette.dart';
import 'package:flutter/material.dart' hide Text;
import '../qoout_numerals.dart';

import '../app_localizations.dart';

Color dhikrCounterProgressColor(double progress) {
  if (progress <= 1 / 3) return const Color(0xFFD64545);
  if (appPalette.cyan && progress <= 2 / 3) return const Color(0xFFE58A2D);
  if (progress <= 2 / 3) return const Color(0xFF846D4A);
  return appPalette.cyan ? appPalette.icon : const Color(0xFF166A46);
}

/// The same ring, centre number and press animation used by guided adhkar and
/// open-ended Tasabih. String labels keep very large BigInt counts intact.
class DhikrCounter extends StatefulWidget {
  const DhikrCounter({
    super.key,
    required this.count,
    required this.target,
    required this.progress,
    required this.ringSize,
    required this.isDark,
    required this.isEnglish,
    required this.countColor,
    required this.onTap,
    this.showCompletion = false,
    this.countTextKey,
    this.tapKey,
  });

  final String count;
  final String target;
  final double progress;
  final double ringSize;
  final bool isDark;
  final bool isEnglish;
  final Color countColor;
  final VoidCallback? onTap;
  final bool showCompletion;
  final Key? countTextKey;
  final Key? tapKey;

  @override
  State<DhikrCounter> createState() => _DhikrCounterState();
}

class _DhikrCounterState extends State<DhikrCounter> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final ringSize = widget.ringSize;
    final isDark = widget.isDark;
    final countColor = widget.countColor;
    final progress = widget.progress.clamp(0.0, 1.0).toDouble();

    return Center(
      child: AnimatedScale(
        scale: _pressed ? .955 : 1,
        duration: const Duration(milliseconds: 95),
        curve: Curves.easeOutCubic,
        child: SizedBox.square(
          dimension: ringSize,
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              key: widget.tapKey,
              customBorder: const CircleBorder(),
              onTap: widget.onTap,
              onHighlightChanged: (value) {
                if (mounted && _pressed != value) {
                  setState(() => _pressed = value);
                }
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: ringSize - 28,
                    height: ringSize - 28,
                    decoration: BoxDecoration(
                      color: isDark ? appPalette.tone(Color(0xFF202D25)) : const Color(0xFFEFF1EF),
                      shape: BoxShape.circle,
                    ),
                  ),
                  SizedBox.square(
                    dimension: ringSize,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: progress),
                      duration: const Duration(milliseconds: 165),
                      curve: Curves.easeOutCubic,
                      builder: (context, animatedProgress, _) => CircularProgressIndicator(
                        value: animatedProgress,
                        strokeWidth: 10,
                        strokeCap: StrokeCap.round,
                        backgroundColor: isDark ? appPalette.tone(Color(0xFF34483B)) : const Color(0xFFF8F9F8),
                        color: dhikrCounterProgressColor(progress),
                      ),
                    ),
                  ),
                  // Keep the current count anchored at the exact center
                  // of the circle. The target and completion labels are
                  // independently positioned below it so they never push
                  // the large number upward.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 125),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: .72, end: 1).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Center(
                      key: ValueKey<String>(widget.count),
                      child: SizedBox(
                        width: ringSize * .80,
                        height: ringSize * .46,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.count,
                            key: widget.countTextKey,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: 'serif',
                              color: countColor,
                              fontSize: ringSize * .30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1.6,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: ringSize * .64,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.isEnglish ? 'of ${widget.target}' : 'من ${widget.target}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.showCompletion)
                    Positioned(
                      bottom: ringSize * .12,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Text(
                          tr('اكتمل الذكر ✓'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: appPalette.tone(Color(0xFF166A46)), fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
