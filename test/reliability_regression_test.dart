import 'package:flutter_test/flutter_test.dart';
import 'support/reliability_scenarios.dart';

void main() {
  test('metadata retries, disposal and search priority', queueScenarios);
  test('timing cache bounds, LRU and late failures', cacheScenarios);
}
