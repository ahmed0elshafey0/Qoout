part of '../main.dart';

class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(textDirection: TextDirection.ltr, crossAxisAlignment: CrossAxisAlignment.start,
          children: [const ShareApkButton(), const SizedBox(width: 10),
            Expanded(child: PageTitle(title: tr('المزيد'), subtitle: tr('إعدادات التطبيق والأدوات الإضافية', 'App settings and additional tools')))]),
        const SizedBox(height: 20),
        _moreTile(
          context,
          Icons.settings_rounded,
          'الإعدادات',
          'اللغة والوضع الليلي ونوع الخط وحجمه',
          onTap: () => Navigator.push(
            context,
            FastPageRoute(builder: (_) => const AppSettingsPage()),
          ),
        ),
        _moreTile(
          context,
          Icons.system_update_alt_rounded,
          'تحديثات التطبيق',
          'تحقّق من أحدث إصدار وحمّله وثبّته',
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const UpdateCenterPage())),
        ),
        _moreTile(
          context,
          Icons.notifications_none_rounded,
          'التنبيهات',
          'تذكير بالأذكار ومواقيت الصلاة',
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const NotificationSettingsPage())),
        ),
        _moreTile(
          context,
          Icons.volume_up_outlined,
          'الأذان',
          'اختر الأذان أو صوت إشعار النظام لكل صلاة',
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const AzanSettingsPage())),
        ),
        _moreTile(
          context,
          Icons.tune_rounded,
          'ضبط يدوي لأوقات الصلاة',
          'قدّم أو أخّر توقيت كل صلاة بالدقائق',
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const PrayerOffsetsPage())),
        ),
        _moreTile(
          context,
          Icons.explore_outlined,
          'القبلة',
          'تعرّف على اتجاه الكعبة المشرفة',
          onTap: () => openQiblaScreen(context),
        ),
        _moreTile(
          context,
          Icons.location_on_outlined,
          'الموقع',
          'عرض موقعك وتحديثه لمواقيت الصلاة',
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const LocationSettingsPage())),
        ),
        _moreTile(
          context,
          Icons.bug_report_outlined,
          'الإبلاغ عن مشكلة',
          'أرسل وصف المشكلة وأرفق صورة إن لزم',
          onTap: () => Navigator.push(
            context,
            FastPageRoute(builder: (_) => const FeedbackPage()),
          ),
        ),
        _moreTile(
          context,
          Icons.info_outline_rounded,
          'عن التطبيق',
          'معلومات عن التطبيق ومطوّره',
          onTap: () => Navigator.push(context, FastPageRoute(builder: (_) => const AboutAppPage())),
        ),
      ],
    );
  }

  Widget _moreTile(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle, {
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: .45), width: .7),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        leading: Icon(icon, color: appPalette.icon, size: 25),
        title: Text(tr(title), style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(tr(subtitle), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11)),
        trailing: Icon(isEnglish ? Icons.chevron_right_rounded : Icons.chevron_left_rounded),
      ),
    );
  }
}

class AppSettingsPage extends StatelessWidget {
  const AppSettingsPage({super.key});

  Future<void> _saveDark(bool value) async {
    appPalette.setDark(value);
    appDarkMode.value = value;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('dark_mode', value);
  }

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

  Future<void> _saveHapticsEnabled(bool value) async {
    appHapticsEnabled.value = value;
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('qoout_haptics_enabled', value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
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
              valueListenable: appDarkMode,
              builder: (context, enabled, _) => SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                visualDensity: VisualDensity.compact,
                secondary: Icon(enabled ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: appPalette.icon),
                title: Text(tr('الوضع الليلي', 'Dark mode'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(
                  enabled ? tr('الوضع الداكن مُفعّل', 'Dark appearance is on') : tr('الوضع الفاتح مُفعّل', 'Light appearance is on'),
                  style: const TextStyle(fontSize: 11),
                ),
                value: enabled,
                onChanged: _saveDark,
              ),
            ),
          ),
          const SizedBox(height: 12),
          _sectionCard(context, title: tr('الألوان المميزة', 'Accent colors'), icon: Icons.palette_outlined,
            child: Wrap(spacing: 10, children: [
              for (final choice in appPalette.dark ? ['green', 'cyan'] : ['green', 'gold'])
                ChoiceChip(label: Text(choice == 'green' ? tr('الأخضر', 'Green') : choice == 'cyan' ? tr('السماوي', 'Cyan') : tr('الذهبي', 'Gold')),
                  selected: choice == (appPalette.dark ? appPalette.night : appPalette.light),
                  onSelected: (_) => appPalette.choose(choice)),
            ])),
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
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    onPressed: hapticsEnabled ? () async {
                      final delivered = await _sendQooutHaptic('test');
                      Map<String, dynamic>? status;
                      try {
                        status = await _qooutHapticsChannel.invokeMapMethod<String, dynamic>('status');
                      } catch (_) {
                        status = null;
                      }
                      if (!context.mounted) return;
                      final hasVibrator = status?['hasVibrator'] == true;
                      final permissionGranted = status?['vibratePermission'] == true;
                      final manufacturer = (status?['manufacturer'] ?? '').toString();
                      final model = (status?['model'] ?? '').toString();
                      final message = status == null
                          ? tr('تعذّر قراءة حالة الاهتزاز من Android. راجع سجل التشغيل ثم أعد الاختبار.', 'Could not read haptic status from Android. Check the run log and try again.')
                          : !permissionGranted
                              ? tr('إذن الاهتزاز غير متاح للتطبيق. أعد تثبيت النسخة بعد التأكد من وجوده في إعدادات Android.', 'The app does not have the VIBRATE permission. Rebuild after confirming VIBRATE is declared in AndroidManifest.')
                          : !hasVibrator
                              ? tr('Android لا يكتشف محرك اهتزاز في الجهاز. اختبر المحرك من قائمة فحص الهاتف.', 'Android does not detect a vibrator. Run the phone hardware test.')
                              : !delivered
                                  ? tr('تعذّر تشغيل محرك الاهتزاز. أعد الاختبار، ثم افحص محرك الجهاز إذا استمرت المشكلة.', 'The vibrator did not accept the request. Try again, then run the device hardware test if it persists.')
                                  : tr('أُرسل اختبار اهتزاز بنبضتين إلى جهاز $manufacturer $model. إذا لم تشعر بهما، أرسل لي نتيجة التشخيص.', 'A two-pulse vibration test was sent to $manufacturer $model. If you did not feel it, share the diagnostic result.');
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(message),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    } : null,
                    icon: const Icon(Icons.vibration_rounded, size: 17),
                    label: Text(tr('اختبار', 'Test')),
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
                    value: selectedFont,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    items: [
                      DropdownMenuItem(value: 'Roboto', child: Text(tr('روبوتو', 'Roboto'), style: const TextStyle(fontFamily: 'Roboto'))),
                      DropdownMenuItem(value: 'TS Hiba', child: Text(tr('تي إس هبة', 'TS Hiba Font'), style: const TextStyle(fontFamily: 'TS Hiba'))),
                      DropdownMenuItem(value: 'Tajawal', child: Text(tr('تجوال', 'Tajawal'), style: const TextStyle(fontFamily: 'Tajawal'))),
                      DropdownMenuItem(value: 'Cairo', child: Text(tr('كايرو', 'Cairo'), style: const TextStyle(fontFamily: 'Cairo'))),
                      DropdownMenuItem(value: 'Amiri', child: Text(tr('أميري', 'Amiri'), style: const TextStyle(fontFamily: 'Amiri'))),
                      DropdownMenuItem(value: 'NotoNaskhArabic', child: Text(tr('نوتو نسخ العربي', 'Noto Naskh Arabic'), style: const TextStyle(fontFamily: 'NotoNaskhArabic'))),
                      DropdownMenuItem(value: 'IBMPlexSansArabic', child: Text(tr('آي بي إم بليكس العربي', 'IBM Plex Sans Arabic'), style: const TextStyle(fontFamily: 'IBMPlexSansArabic'))),
                      DropdownMenuItem(value: 'ReadexPro', child: Text(tr('ريدكس برو', 'Readex Pro'), style: const TextStyle(fontFamily: 'ReadexPro'))),
                      DropdownMenuItem(value: 'Alexandria', child: Text(tr('الإسكندرية', 'Alexandria'), style: const TextStyle(fontFamily: 'Alexandria'))),
                      DropdownMenuItem(value: 'Almarai', child: Text(tr('المراعي', 'Almarai'), style: const TextStyle(fontFamily: 'Almarai'))),
                      DropdownMenuItem(value: 'ElMessiri', child: Text(tr('المصري', 'El Messiri'), style: const TextStyle(fontFamily: 'ElMessiri'))),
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
                          tr('قُوت | بسم الله الرحمن الرحيم | سبحان الله وبحمده', 'Qoout | In the name of Allah | Glory be to Allah'),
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
