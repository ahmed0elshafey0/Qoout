import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/quran/khatma_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every duration covers all 604 pages once without empty awrad', () {
    for (var days = 1; days <= 604; days++) {
      final plan = KhatmaPlan(days: days, completedWards: 0, startedAt: DateTime(2026, 11, 13));
      var expected = 1;
      final lengths = <int>[];
      for (var index = 0; index < days; index++) {
        final wird = plan.wird(index);
        expect(wird.number, index + 1);
        expect(wird.firstPage, expected, reason: '$days days, wird $index');
        expect(wird.lastPage, greaterThanOrEqualTo(wird.firstPage));
        lengths.add(wird.lastPage - wird.firstPage + 1);
        expected = wird.lastPage + 1;
      }
      expect(expected, 605);
      lengths.sort();
      expect(lengths.last - lengths.first, lessThanOrEqualTo(1));
    }
  });

  test('restores progress and reminder, completes once, then stops reminders', () async {
    SharedPreferences.setMockInitialValues({
      'qoout_khatma_current_page': 87, 'qoout_khatma_completed_count': 2,
    });
    final store = KhatmaStore();
    await store.load();
    expect(store.plan, isNull);
    expect(store.lastPage, 87);
    expect(store.completedKhatmas, 2);
    await store.start(2);
    await store.setReminder(true, hour: 7, minute: 5);
    await store.completeCurrentWird();
    final restored = KhatmaStore();
    await restored.load();
    expect(restored.plan!.currentWird.firstPage, 303);
    expect(restored.plan!.reminderEnabled, isTrue);
    expect(restored.plan!.reminderHour, 7);
    expect(restored.plan!.reminderMinute, 5);
    await restored.completeCurrentWird();
    await restored.completeCurrentWird();
    expect(restored.plan!.isComplete, isTrue);
    expect(restored.plan!.reminderEnabled, isFalse);
    expect(restored.completedKhatmas, 3);
    await restored.deletePlan();
    final deleted = KhatmaStore();
    await deleted.load();
    expect(deleted.plan, isNull);
    expect(deleted.completedKhatmas, 3);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('qoout_khatma_current_page'), 87);
    expect(prefs.getInt('qoout_khatma_completed_count'), 2);
    expect(KhatmaStore.planFromPreferences(prefs), isNull);
    store.dispose(); restored.dispose(); deleted.dispose();
  });

  test('rejects invalid durations and times without changing the saved plan', () async {
    SharedPreferences.setMockInitialValues({});
    final store = KhatmaStore();
    await expectLater(store.start(0), throwsArgumentError);
    await expectLater(store.start(605), throwsArgumentError);
    await store.start(30);
    await expectLater(store.setReminder(true, hour: 24), throwsArgumentError);
    expect(store.plan!.days, 30);
    expect(store.plan!.reminderEnabled, isFalse);
    await store.setReminder(true, hour: 23, minute: 30);
    await store.setReminder(false);
    final restored = KhatmaStore();
    await restored.load();
    expect(restored.plan!.reminderEnabled, isFalse);
    expect(restored.plan!.reminderHour, 23);
    store.dispose(); restored.dispose();
  });
}
