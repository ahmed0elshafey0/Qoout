import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qoout/app_palette.dart';
import 'package:qoout/brand_avatar.dart';

void main() {
  testWidgets('home logo remains white on green across theme changes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await appPalette.load();
    addTearDown(() {
      appPalette.setDark(false);
    });
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: ProfileAvatar())),
    );
    for (final choice in [
      (false, 'green'),
      (false, 'gold'),
      (true, 'green'),
      (true, 'cyan'),
    ]) {
      appPalette.setDark(choice.$1);
      await appPalette.choose(choice.$2);
      await tester.pump();
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(QooutLogo),
          matching: find.byType(Container),
        ),
      );
      expect(
        (container.decoration as BoxDecoration).color,
        const Color(0xFF166A46),
      );
      expect(
        tester.widget<SvgPicture>(find.byType(SvgPicture)).colorFilter,
        const ColorFilter.mode(Colors.white, BlendMode.srcIn),
      );
    }
  });
  testWidgets('logo colors rebuild immediately for all four palettes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await appPalette.load();
    addTearDown(() {
      appPalette.setDark(false);
    });
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: QooutLogo())),
    );
    Future<void> check(
      bool dark,
      String accent,
      Color background,
      Color foreground,
    ) async {
      appPalette.setDark(dark);
      await appPalette.choose(accent);
      await tester.pump();
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(QooutLogo),
          matching: find.byType(Container),
        ),
      );
      expect((container.decoration as BoxDecoration).color, background);
      expect(
        tester.widget<SvgPicture>(find.byType(SvgPicture)).colorFilter,
        ColorFilter.mode(foreground, BlendMode.srcIn),
      );
    }

    await check(false, 'green', const Color(0xFF166A46), Colors.white);
    await check(
      false,
      'gold',
      const Color(0xFF166A46),
      const Color(0xFF846E4C),
    );
    await check(true, 'green', Colors.black, const Color(0xFF72B58E));
    await check(true, 'cyan', Colors.black, const Color(0xFF00B8B8));
  });
}
