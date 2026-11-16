/// The ring advances to the next decade as soon as the current count reaches
/// its milestone: 0..99 -> 100, 100..999 -> 1000, 1000..9999 -> 10000.
BigInt nextTasbihMilestone(BigInt count) {
  if (count.isNegative) throw ArgumentError.value(count, 'count');
  final digits = count.toString().length;
  return BigInt.from(10).pow(digits < 2 ? 2 : digits);
}

double tasbihMilestoneProgress(BigInt count) {
  final target = nextTasbihMilestone(count);
  // Divide as integers first; count.toDouble()/target.toDouble() would become
  // infinity/infinity (NaN) when the counter grows beyond double's range.
  final millionths = count * BigInt.from(1000000) ~/ target;
  return millionths.toInt() / 1000000;
}
