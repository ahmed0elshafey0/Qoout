import 'package:flutter_test/flutter_test.dart';

import 'package:qoout/tasbih_progress.dart';

void main() {
  test('milestones change at 100, 1000 and each subsequent decade', () {
    const cases = {
      0: 100, 1: 100, 99: 100,
      100: 1000, 999: 1000,
      1000: 10000, 9999: 10000,
      10000: 100000,
    };
    for (final item in cases.entries) {
      expect(nextTasbihMilestone(BigInt.from(item.key)), BigInt.from(item.value));
    }
    expect(tasbihMilestoneProgress(BigInt.from(99)), closeTo(.99, .000001));
    expect(tasbihMilestoneProgress(BigInt.from(100)), closeTo(.1, .000001));
    expect(tasbihMilestoneProgress(BigInt.from(1000)), closeTo(.1, .000001));
  });

  test('arbitrarily large counts keep finite ring progress', () {
    final count = BigInt.from(10).pow(500);
    expect(nextTasbihMilestone(count), BigInt.from(10).pow(501));
    final progress = tasbihMilestoneProgress(count);
    expect(progress.isFinite, isTrue);
    expect(progress, closeTo(.1, .000001));
  });
}
