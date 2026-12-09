part of '../main.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        Row(
          children: [
            const SizedBox(width: 48),
            Expanded(
              child: Text(
                tr('المزيد', 'More'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const ShareApkButton(),
          ],
        ),
        const SizedBox(height: 20),
        _section(context, tr('التفضيلات', 'Preferences'), [
          _destination(context, Icons.settings_rounded,
            tr('الإعدادات', 'Settings'), const AppSettingsPage()),
        ]),
        const SizedBox(height: 20),
        _section(context, tr('الصلاة والتنبيهات', 'Prayer and notifications'), [
          _destination(context, Icons.volume_up_outlined,
            tr('الأذان', 'Adhan'), const AzanSettingsPage(), islamIcon: 'adhan'),
          _destination(context, Icons.notifications_none_rounded,
            tr('التنبيهات', 'Notifications'), const NotificationSettingsPage()),
          _destination(context, Icons.location_on_outlined,
            tr('الموقع', 'Location'), const LocationSettingsPage()),
          _destination(context, Icons.tune_rounded,
            tr('ضبط يدوي لأوقات الصلاة', 'Prayer time adjustments'),
            const PrayerOffsetsPage()),
          _tile(context, Icons.explore_outlined, tr('القبلة', 'Qibla'),
            () => openQiblaScreen(context), islamIcon: 'qibla-compass'),
        ]),
        const SizedBox(height: 20),
        _section(context, tr('الدعم', 'Support'), [
          _destination(context, Icons.system_update_alt_rounded,
            tr('تحديثات قُوت', 'Qoout updates'), const UpdateCenterPage()),
          _destination(context, Icons.bug_report_outlined,
            tr('الإبلاغ عن مشكلة', 'Report an issue'), const FeedbackPage()),
          _destination(context, Icons.info_outline_rounded,
            tr('عن التطبيق', 'About'), const AboutAppPage()),
        ]),
      ],
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> items) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
          child: Text(title, style: theme.textTheme.titleSmall?.copyWith(
            color: colors.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          )),
        ),
        Material(
          color: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: colors.outlineVariant.withValues(alpha: .45)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  indent: 16,
                  endIndent: 16,
                  color: colors.outlineVariant.withValues(alpha: .35),
                ),
              items[i],
            ],
          ]),
        ),
      ],
    );
  }

  Widget _destination(
    BuildContext context, IconData icon, String title, Widget page, {
    String? islamIcon,
  }) => _tile(context, icon, title, () {
    Navigator.of(context).push(FastPageRoute(builder: (_) => page));
  }, islamIcon: islamIcon);

  Widget _tile(
    BuildContext context, IconData icon, String title, VoidCallback onTap, {
    String? islamIcon,
  }) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    leading: islamIcon == null
        ? Icon(icon, color: appPalette.icon, size: 23)
        : QooutIslamIcon(islamIcon, color: appPalette.icon, size: 23),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    trailing: Icon(
      Icons.chevron_right_rounded,
      size: 20,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

}

class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({super.key});

  Future<void> _saveFontScale(double value) async {
    appFontScale.value = value;
    final prefs = await QoootPrefs.instance();
    await prefs.setDouble('font_scale', value);
  }

  Future<void> _saveLanguage(String value) async {
    appLanguage.value = value;
    final prefs = await QoootPrefs.instance();
    await prefs.setString('app_language', value);
  }

  Future<void> _saveFontFamily(String value) async {
    appFontFamily.value = value;
    final prefs = await QoootPrefs.instance();
    await prefs.setString('app_font_family', value);
  }

  Future<void> _saveNumeralStyle(bool indic) async {
    qooutIndicNumerals.value = indic;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool(qooutIndicNumeralsKey, indic);
    await QooutHomeWidgetService.refreshNumberFormatting();
  }

  Future<void> _saveHapticsEnabled(bool value) async {
    appHapticsEnabled.value = value;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('qoout_haptics_enabled', value);
  }

  String _fontSortKey(String label) => label
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .toLowerCase();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fonts = [
      ('Roboto', 'روبوتو', 'Roboto'),
      ('TS Hiba', 'تي إس هبة', 'TS Hiba Font'),
      ('Tajawal', 'تجوال', 'Tajawal'),
      ('Cairo', 'كايرو', 'Cairo'),
      ('Amiri', 'أميري', 'Amiri'),
      ('NotoNaskhArabic', 'نوتو نسخ العربي', 'Noto Naskh Arabic'),
      ('IBMPlexSansArabic', 'آي بي إم بليكس العربي', 'IBM Plex Sans Arabic'),
      ('ReadexPro', 'ريدكس برو', 'Readex Pro'),
      ('Alexandria', 'الإسكندرية', 'Alexandria'),
      ('Almarai', 'المراعي', 'Almarai'),
      ('ElMessiri', 'المصري', 'El Messiri'),
    ]..sort((a, b) {
      final first = isEnglish ? a.$3 : a.$2;
      final second = isEnglish ? b.$3 : b.$2;
      return _fontSortKey(first).compareTo(_fontSortKey(second));
    });
    return Scaffold(
      appBar: AppBar(title: Text(tr('الإعدادات', 'Settings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          _sectionCard(
            context,
            title: tr('اللغة', 'Language'),
            icon: Icons.language_rounded,
            child: ValueListenableBuilder<String>(
              valueListenable: appLanguage,
              builder: (context, language, _) => SegmentedButton<String>(
                showSelectedIcon: true,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10, vertical: 11)),
                  textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                segments: [
                  ButtonSegment(value: 'ar', label: Text(tr('العربية', 'Arabic')), icon: const Icon(Icons.translate_rounded, size: 18)),
                  ButtonSegment(value: 'en', label: Text(tr('الإنجليزية', 'English')), icon: const Icon(Icons.language_rounded, size: 18)),
                ],
                selected: {language},
                onSelectionChanged: (selection) => _saveLanguage(selection.first),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: tr('المظهر', 'Appearance'),
            icon: Icons.contrast_rounded,
            child: ValueListenableBuilder<bool>(
              valueListenable: _followSystemAppearance,
              builder: (context, followsSystem, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('اتباع مظهر الهاتف', 'Follow system appearance')),
                    value: followsSystem,
                    onChanged: _setFollowSystemAppearance,
                  ),
                  if (!followsSystem)
                    ValueListenableBuilder<bool>(
                      valueListenable: appDarkMode,
                      builder: (context, dark, _) => SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(value: false, label: Text(tr('فاتح', 'Light'))),
                          ButtonSegment(value: true, label: Text(tr('داكن', 'Dark'))),
                        ],
                        selected: {dark},
                        onSelectionChanged: (choice) => _setManualAppAppearance(choice.single),
                      ),
                    ),
                  const SizedBox(height: 10),
                  const Divider(),
                  const _AppearanceAccentOptions(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: tr('الاهتزاز', 'Vibration'),
            icon: Icons.vibration_rounded,
            child: ValueListenableBuilder<bool>(
              valueListenable: appHapticsEnabled,
              builder: (context, hapticsEnabled, _) => Row(
                children: [
                  Expanded(
                    child: Text(
                      hapticsEnabled
                          ? tr('اهتزاز قصير عند إتمام الذكر ومحاذاة القبلة.', 'A short vibration on dhikr completion and Qibla alignment.')
                          : tr('الاهتزاز متوقف داخل التطبيق.', 'Vibration is turned off in the app.'),
                      style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.4),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: hapticsEnabled ? tr('إيقاف الاهتزاز', 'Turn vibration off') : tr('تشغيل الاهتزاز', 'Turn vibration on'),
                    child: Switch.adaptive(
                      value: hapticsEnabled,
                      onChanged: _saveHapticsEnabled,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: tr('نوع الخط', 'Font family'),
            icon: Icons.font_download_outlined,
            child: ValueListenableBuilder<String>(
              valueListenable: appFontFamily,
              builder: (context, selectedFont, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedFont,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: [
                      for (final font in fonts)
                        DropdownMenuItem(
                          value: font.$1,
                          child: Text(tr(font.$2, font.$3),
                            style: TextStyle(fontFamily: font.$1)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) _saveFontFamily(value);
                    },
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: .055),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Column(
                      children: [
                        Text(
                          tr('معاينة الخط المختار', 'Selected font preview'),
                          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr(
                            'قُوت | بسم الله الرحمن الرحيم | سبحان الله وبحمده\u00A0|\u00A0123',
                            'Qoout | In the name of Allah | Glory be to Allah\u00A0|\u00A0123',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: selectedFont, fontSize: 18, fontWeight: FontWeight.w700, color: colors.onSurface, height: 1.65),
                        ),
                      ],
                    ),
                  ),
                  if (selectedFont == 'TS Hiba') ...[
                    const SizedBox(height: 7),
                    Text(
                      tr('تم ضبط TS Hiba على حجم أساسي أكبر بنسبة 40%؛ وتظل قيمة 100% في شريط الحجم هي الحجم الطبيعي لهذا الخط.', 'TS Hiba uses a 40% larger base size; 100% on the size slider is this font’s normal size.'),
                      style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11, height: 1.45),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: tr('شكل الأرقام', 'Numeral style'),
            icon: Icons.pin_outlined,
            child: ValueListenableBuilder<bool>(
              valueListenable: qooutIndicNumerals,
              builder: (context, indic, _) => DropdownButtonFormField<bool>(
                initialValue: indic,
                isExpanded: true,
                decoration: InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: [
                  DropdownMenuItem(
                    value: false,
                    child: Text(tr('الأرقام العربية (123)', 'Western Arabic digits (123)'),
                        formatNumerals: false),
                  ),
                  DropdownMenuItem(
                    value: true,
                    child: Text(tr('الأرقام الهندية (١٢٣)', 'Arabic-Indic digits (١٢٣)'),
                        formatNumerals: false),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) _saveNumeralStyle(value);
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(
            context,
            title: tr('حجم الخط', 'Text size'),
            icon: Icons.format_size_rounded,
            child: ValueListenableBuilder<double>(
              valueListenable: appFontScale,
              builder: (context, scale, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(tr('حجم النص في التطبيق', 'App text size'), style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text('${(scale * 100).round()}%', style: TextStyle(color: colors.primary, fontWeight: FontWeight.w900)),
                    ],
                  ),
                  Slider(
                    value: scale,
                    min: .85,
                    max: 1.30,
                    divisions: 9,
                    label: '${(scale * 100).round()}%',
                    onChanged: _saveFontScale,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(tr('صغير', 'Small'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
                      TextButton.icon(
                        onPressed: () => _saveFontScale(1.0),
                        icon: const Icon(Icons.restart_alt_rounded, size: 16),
                        label: Text(tr('إعادة الافتراضي', 'Reset to default'), style: const TextStyle(fontSize: 11)),
                      ),
                      Text(tr('كبير', 'Large'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .4), width: .7),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: appPalette.icon),
              const SizedBox(width: 9),
              Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: colors.onSurface)),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: Theme.of(context).dividerColor.withValues(alpha: .35)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _AppearanceAccentOptions extends StatelessWidget {
  const _AppearanceAccentOptions();

  Future<void> _pick(BuildContext context, bool darkMode) async {
    final color = await showDialog<Color>(
      context: context,
      builder: (context) => _AccentColorDialog(
        initialColor: appPalette.customAccent ?? appPalette.icon,
        darkMode: darkMode,
      ),
    );
    if (color != null) {
      await appPalette.choose(AppPalette.accentHex(color), darkMode: darkMode);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: appPalette,
        builder: (context, _) {
          final dark = appPalette.dark;
          final selected = appPalette.selectedAccent;
          final custom = appPalette.customAccent;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                dark
                    ? tr('ألوان المظهر الداكن', 'Dark appearance colors')
                    : tr('ألوان المظهر الفاتح', 'Light appearance colors'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: _AppearanceAccentButton(
                      label: tr('الأخضر', 'Green'),
                      swatch: const _AccentSwatch(color: Color(0xFF166A46)),
                      selected: selected == 'green',
                      onTap: () => appPalette.choose('green', darkMode: dark),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 5,
                    child: _AppearanceAccentButton(
                      label: tr('الأزرق', 'Blue'),
                      swatch: const _AccentSwatch(color: AppPalette.blueAccent),
                      selected: selected == 'blue',
                      onTap: () => appPalette.choose('blue', darkMode: dark),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 6,
                    child: _AppearanceAccentButton(
                      label: tr('لون مخصص', 'Custom color'),
                      swatch: custom == null
                          ? const Icon(Icons.colorize_outlined, size: 16)
                          : _AccentSwatch(color: custom),
                      selected: custom != null,
                      onTap: () => _pick(context, dark),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
}

class _AppearanceAccentButton extends StatelessWidget {
  const _AppearanceAccentButton({
    required this.label,
    required this.swatch,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Widget swatch;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.primaryContainer : Colors.transparent,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      swatch,
                      const SizedBox(width: 4),
                      Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? colors.onPrimaryContainer : colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      );
}

class _AccentColorDialog extends StatefulWidget {
  const _AccentColorDialog({
    required this.initialColor,
    required this.darkMode,
  });

  final Color initialColor;
  final bool darkMode;

  static const lightSuggestions = [
    Color(0xFF356B58), Color(0xFF22747A), Color(0xFF336782),
    Color(0xFF4B5C9C), Color(0xFF72568F), Color(0xFF8B4D72),
    Color(0xFFA04D4E), Color(0xFF9A592F), Color(0xFF716629),
    Color(0xFF526676),
  ];

  static const darkSuggestions = [
    Color(0xFF8FC9AD), AppPalette.darkCyanSuggestion, Color(0xFF83BDD8),
    Color(0xFF9BA8EA), Color(0xFFC3ACE6), Color(0xFFDDA7C8),
    Color(0xFFF1A6A0), Color(0xFFE9AF87), Color(0xFFD6C37D),
    Color(0xFFA0B9CA),
  ];

  @override
  State<_AccentColorDialog> createState() => _AccentColorDialogState();
}

class _AccentColorDialogState extends State<_AccentColorDialog> {
  late HSLColor _color;
  late final TextEditingController _hex;
  bool _valid = true;
  bool _showCustomControls = false;

  @override
  void initState() {
    super.initState();
    _color = HSLColor.fromColor(widget.initialColor);
    _hex = TextEditingController(text: AppPalette.accentHex(widget.initialColor));
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _adjust(HSLColor color) {
    setState(() {
      _color = color;
      _valid = true;
      _hex.text = AppPalette.accentHex(color.toColor());
    });
  }

  Widget _suggestion(BuildContext context, Color color) {
    final selected = color.toARGB32() == _color.toColor().toARGB32();
    final contrast = color.computeLuminance() > .179 ? Colors.black : Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: AppPalette.accentHex(color),
        child: InkResponse(
          onTap: () => _adjust(HSLColor.fromColor(color)),
          radius: 24,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? contrast : Theme.of(context).colorScheme.outlineVariant,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: selected ? Icon(Icons.check, size: 20, color: contrast) : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('اختيار لون مخصص', 'Choose a custom color')),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              height: 44,
              decoration: BoxDecoration(
                color: _color.toColor(),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr('ألوان مقترحة', 'Suggested colors'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Wrap(
              children: [
                for (final color in widget.darkMode
                    ? _AccentColorDialog.darkSuggestions
                    : _AccentColorDialog.lightSuggestions)
                  _suggestion(context, color),
              ],
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => setState(() {
                _showCustomControls = !_showCustomControls;
                if (!_showCustomControls && !_valid) {
                  _hex.text = AppPalette.accentHex(_color.toColor());
                  _valid = true;
                }
              }),
              icon: Icon(_showCustomControls ? Icons.expand_less : Icons.colorize_outlined),
              label: Text(tr('اختيار لون آخر', 'Choose another color')),
            ),
            if (_showCustomControls) ...[
              Text(tr('درجة اللون', 'Hue')),
              Slider(
                value: _color.hue.clamp(0.0, 359.9).toDouble(),
                max: 359.9,
                onChanged: (value) => _adjust(_color.withHue(value)),
              ),
              Text(tr('التشبّع', 'Saturation')),
              Slider(value: _color.saturation,
                  onChanged: (value) => _adjust(_color.withSaturation(value))),
              Text(tr('الإضاءة', 'Lightness')),
              Slider(value: _color.lightness,
                  onChanged: (value) => _adjust(_color.withLightness(value))),
              TextField(
                controller: _hex,
                textDirection: TextDirection.ltr,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: tr('رمز اللون (HEX)', 'HEX color'),
                  hintText: '#166A46',
                  errorText: _valid ? null : tr('اكتب ٦ خانات HEX', 'Enter six HEX digits'),
                ),
                onChanged: (value) {
                  final color = AppPalette.parseAccentHex(value);
                  setState(() {
                    _valid = color != null;
                    if (color != null) _color = HSLColor.fromColor(color);
                  });
                },
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('إلغاء', 'Cancel'))),
          FilledButton(
            onPressed: _valid ? () => Navigator.pop(context, _color.toColor()) : null,
            child: Text(tr('تطبيق', 'Apply')),
          ),
        ],
      );
}
