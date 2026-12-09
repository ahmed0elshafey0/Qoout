import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qoout/data/tasabih.dart';
import 'package:qoout/tasbih_counter_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('keeps an exact total beyond the native integer limit and restores it', () async {
    final starting = BigInt.parse('9999999999999999999999999999999999999999');
    SharedPreferences.setMockInitialValues({TasbihCounterStore.totalKey: starting.toString()});
    final store = TasbihCounterStore();
    await store.increment('subhan_allah');
    expect(store.total, starting + BigInt.one);
    final restored = TasbihCounterStore();
    await restored.load();
    expect(restored.total, starting + BigInt.one);
    store.dispose();
    restored.dispose();
  });

  test('rapid taps and a total reset persist in the order the user entered them', () async {
    SharedPreferences.setMockInitialValues({});
    final store = TasbihCounterStore();
    await store.load();
    await Future.wait([
      store.increment('subhan_allah'), store.increment('subhan_allah'), store.resetTotal(), store.increment('subhan_allah'),
    ]);
    expect(store.total, BigInt.one);
    final restored = TasbihCounterStore();
    await restored.load();
    expect(restored.total, BigInt.one);
    store.dispose();
    restored.dispose();
  });

  test('a failed preferences load can be retried', () async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    final store = TasbihCounterStore(preferences: () {
      if (calls++ == 0) throw StateError('Temporary storage failure');
      return SharedPreferences.getInstance();
    });
    await expectLater(store.load(), throwsStateError);
    await store.increment('subhan_allah');
    expect(store.total, BigInt.one);
    store.dispose();
  });

  test('formula totals survive reopening and only the selected total resets', () async {
    SharedPreferences.setMockInitialValues({TasbihCounterStore.totalKey: '17'});
    final store = TasbihCounterStore();
    await store.increment('subhan_allah');
    await store.increment('subhan_allah');
    await store.increment('alhamdulillah');
    expect(store.total, BigInt.from(20));
    expect(store.totalFor('subhan_allah'), BigInt.from(2));
    expect(store.totalFor('alhamdulillah'), BigInt.one);
    await store.resetEntry('subhan_allah');
    final restored = TasbihCounterStore();
    await restored.load();
    expect(restored.totalFor('subhan_allah'), BigInt.zero);
    expect(restored.totalFor('alhamdulillah'), BigInt.one);
    expect(restored.total, BigInt.from(18)); // The 17 legacy counts stay intact.
    await restored.resetTotal();
    final afterReset = TasbihCounterStore();
    await afterReset.load();
    expect(afterReset.total, BigInt.zero); // Old v1 must never resurrect.
    expect(afterReset.totalFor('alhamdulillah'), BigInt.zero);
    store.dispose(); restored.dispose(); afterReset.dispose();
  });

  test('catalogue has distinct entries and explicit authentic references', () {
    expect(propheticTasabih, hasLength(12));
    expect(propheticTasabih.map((entry) => entry.id).toSet(), hasLength(12));
    for (final entry in propheticTasabih) {
      expect(entry.text.trim(), isNotEmpty);
      expect(entry.sourceAr, anyOf(startsWith('صحيح البخاري'), startsWith('صحيح مسلم')));
      expect(Uri.parse(entry.sourceUrl).host, 'sunnah.com');
    }
  });
}
