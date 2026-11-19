import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/home_layout_preferences.dart';

void main() {
  test('default home order keeps hadith then library and dua', () {
    expect(HomeLayoutPreferences.normalizeOrder(null),
        ['hadith', 'library', 'dua', 'asma', 'tools']);
  });

  test('old, duplicate and unknown saved ids are normalized', () {
    expect(HomeLayoutPreferences.normalizeOrder(
        ['tools', 'library', 'library', 'unknown']),
        ['tools', 'library', 'hadith', 'dua', 'asma']);
  });

  test('new Names card appears under Dua for previously saved layouts', () {
    expect(HomeLayoutPreferences.normalizeOrder(
      ['hadith', 'library', 'dua', 'tools']),
      ['hadith', 'library', 'dua', 'asma', 'tools']);
  });

  test('Names of Allah can be hidden', () {
    expect(HomeLayoutPreferences.normalizeHidden(['asma']), {'asma'});
  });

  test('only known optional sections can be hidden', () {
    expect(HomeLayoutPreferences.normalizeHidden(
        ['hadith', 'quran', 'dhikr', 'tools', 'hadith']),
        {'hadith', 'tools'});
  });

  test('home layout survives reopening preferences', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await HomeLayoutPreferences.save(
        ['dua', 'asma', 'hadith', 'library', 'tools'], {'library'});
    final persisted = await HomeLayoutPreferences.load();
    expect(persisted.order, ['dua', 'asma', 'hadith', 'library', 'tools']);
    expect(persisted.hidden, {'library'});
  });
}
