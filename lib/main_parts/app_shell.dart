part of '../main.dart';

class DhikrApp extends StatelessWidget {
  const DhikrApp({super.key});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: appPalette,
        builder: (context, _) {
          return ValueListenableBuilder<String>(
            valueListenable: appLanguage,
            builder: (context, language, _) => ValueListenableBuilder<bool>(
              valueListenable: appDarkMode,
              builder: (context, isDark, _) => ValueListenableBuilder<double>(
                valueListenable: appFontScale,
                builder: (context, scale, _) => ValueListenableBuilder<String>(
                  valueListenable: appFontFamily,
                  builder: (context, selectedFontFamily, _) => MaterialApp(
                    debugShowCheckedModeBanner: false,
                    title: language == 'en' ? 'Qoout' : 'قُوت',
                    locale: Locale(language),
                    supportedLocales: const [Locale('ar'), Locale('en')],
                    localizationsDelegates:
                        GlobalMaterialLocalizations.delegates,
                    themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
                    theme: ThemeData(
                      useMaterial3: true,
                      switchTheme: cleanSwitchTheme(appPalette.icon),
                      scaffoldBackgroundColor: pageBg,
                      colorScheme: ColorScheme.fromSeed(
                        seedColor: green,
                        primary: green,
                        brightness: Brightness.light,
                      ).copyWith(surface: Colors.white, primary: appPalette.light == 'gold' ? appPalette.icon : null, secondary: appPalette.light == 'gold' ? appPalette.icon : null),
                      fontFamily: selectedFontFamily,
                      iconTheme: IconThemeData(color: appPalette.icon),
                      iconButtonTheme: IconButtonThemeData(
                        style: IconButton.styleFrom(
                          foregroundColor: appPalette.icon,
                        ),
                      ),
                      listTileTheme:
                          ListTileThemeData(iconColor: appPalette.icon),
                      appBarTheme: AppBarTheme(
                        backgroundColor: pageBg,
                        foregroundColor: ink,
                        iconTheme: IconThemeData(color: appPalette.icon),
                        elevation: 0,
                        centerTitle: true,
                      ),
                      cardTheme: const CardThemeData(color: Colors.white),
                      navigationBarTheme: NavigationBarThemeData(
                        iconTheme: WidgetStatePropertyAll(
                          IconThemeData(color: appPalette.icon),
                        ),
                        backgroundColor: Colors.white,
                        indicatorColor: green.withValues(alpha: .12),
                      ),
                      pageTransitionsTheme: PageTransitionsTheme(
                        builders: {
                          TargetPlatform.android:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.iOS:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.linux:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.windows:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.macOS:
                              const FadeUpwardsPageTransitionsBuilder(),
                        },
                      ),
                    ),
                    darkTheme: ThemeData(
                      useMaterial3: true,
                      switchTheme: cleanSwitchTheme(appPalette.icon),
                      brightness: Brightness.dark,
                      fontFamily: selectedFontFamily,
                      colorScheme: ColorScheme.fromSeed(
                        seedColor: green,
                        brightness: Brightness.dark,
                      ),
                      scaffoldBackgroundColor:
                          appPalette.tone(Color(0xFF101713)),
                      dividerColor: appPalette.tone(Color(0xFF26372E)),
                      iconTheme: IconThemeData(color: appPalette.icon),
                      textTheme: ThemeData.dark().textTheme.apply(
                            fontFamily: selectedFontFamily,
                            bodyColor: const Color(0xFFE8F0EA),
                            displayColor: const Color(0xFFF3F7F4),
                          ),
                      appBarTheme: AppBarTheme(
                        backgroundColor: appPalette.tone(Color(0xFF101713)),
                        foregroundColor: Color(0xFFE8F0EA),
                        iconTheme: IconThemeData(color: appPalette.icon),
                        elevation: 0,
                        centerTitle: true,
                      ),
                      cardTheme: CardThemeData(
                        color: appPalette.tone(Color(0xFF1A241E)),
                        elevation: 0,
                      ),
                      navigationBarTheme: NavigationBarThemeData(
                        backgroundColor: appPalette.tone(Color(0xFF18221C)),
                        indicatorColor: appPalette.tone(Color(0x443E9B70)),
                        iconTheme: WidgetStatePropertyAll(
                          IconThemeData(color: appPalette.icon),
                        ),
                      ),
                      pageTransitionsTheme: PageTransitionsTheme(
                        builders: {
                          TargetPlatform.android:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.iOS:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.linux:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.windows:
                              const FadeUpwardsPageTransitionsBuilder(),
                          TargetPlatform.macOS:
                              const FadeUpwardsPageTransitionsBuilder(),
                        },
                      ),
                    ),
                    builder: (context, child) => MediaQuery(
                      // TS Hiba has a naturally smaller visual size than the previous
                      // default. Its 100% preference baseline is therefore 1.40x.
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(
                          scale * (selectedFontFamily == 'TS Hiba' ? 1.4 : 1.0),
                        ),
                      ),
                      child: Directionality(
                        textDirection: language == 'ar'
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: child!,
                      ),
                    ),
                    home: const AppEntry(),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

class AppEntry extends StatefulWidget {
  const AppEntry({super.key});
  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> with WidgetsBindingObserver {
  bool _floatingAdhkarRefreshInProgress = false;

  Future<void> _refreshFloatingAdhkarQueue() async {
    if (_floatingAdhkarRefreshInProgress) return;
    _floatingAdhkarRefreshInProgress = true;
    try {
      await FloatingAdhkarService.reschedule();
    } catch (error) {
      debugPrint('Qoout floating adhkar refresh failed: $error');
    } finally {
      _floatingAdhkarRefreshInProgress = false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_initializeBackgroundServices());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        onboardingDone &&
        _backgroundServicesStarted) {
      // Refill the short floating-adhkar queue when the user returns to Qoout,
      // without adding hundreds of alarms to Android's shared alarm queue.
      unawaited(_refreshFloatingAdhkarQueue());
      unawaited(_refreshReminderSchedules());
    }
  }

  Future<void> _refreshReminderSchedules() async {
    try {
      await DhikrNotifications.instance.rescheduleSavedSettingsIfNeeded();
    } catch (error) {
      debugPrint('Qoout reminder refresh on resume failed: $error');
    }
  }

  Future<void> _initializeBackgroundServices() async {
    if (!onboardingDone || _backgroundServicesStarted) return;
    _backgroundServicesStarted = true;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    try { await QuranAudioController.instance.initializeMediaControls(); }
    catch (error) { debugPrint('Quran media session initialization: $error'); }
    try {
      await DhikrNotifications.instance.initialize();
      await DhikrNotifications.instance.rescheduleSavedSettingsIfNeeded();
      await _refreshFloatingAdhkarQueue();
      await _checkAndNotifyAppUpdate();
    } catch (error, stackTrace) {
      debugPrint('Qoout background notification setup failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _checkAndNotifyAppUpdate() async {
    final service = QooutUpdateService();
    if (!service.isConfigured) return;
    final prefs = await QoootPrefs.instance();
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      // Manifest is a very small JSON file; check on every app launch so a
      // newly published release is discovered at the user's next visit.
      final result = await service.checkForUpdate();
      await prefs.setInt('qoout_update_last_check_at', now);
      if (!result.hasUpdate) return;
      final notifiedCode = prefs.getInt('qoout_update_last_notified_code') ?? 0;
      if (notifiedCode != result.manifest.versionCode) {
        try {
          await DhikrNotifications.instance.showUpdateAvailableNotification(
            version: result.manifest.latestVersion,
            releaseNotes: result.manifest.releaseNotes,
          );
          await prefs.setInt(
            'qoout_update_last_notified_code',
            result.manifest.versionCode,
          );
        } catch (notificationError) {
          debugPrint(
            'Qoout update notification could not be shown: $notificationError',
          );
        }
      }
      if (result.manifest.forceUpdate && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (dialogContext) => AlertDialog(
              title: Text(tr('تحديث إلزامي', 'Required update')),
              content: Text(
                tr(
                  'يلزم تثبيت الإصدار ${result.manifest.latestVersion} لمتابعة استخدام قُوت.',
                  'Install version ${result.manifest.latestVersion} to continue using Qoout.',
                ),
              ),
              actions: [
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    Navigator.of(context).push(
                      FastPageRoute(builder: (_) => const UpdateCenterPage()),
                    );
                  },
                  icon: const Icon(Icons.system_update_alt_rounded),
                  label: Text(tr('تحديث الآن', 'Update now')),
                ),
              ],
            ),
          );
        });
      }
    } catch (error, stackTrace) {
      debugPrint('Qoout update check failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> _finishIntro() async {
    final prefs = await QoootPrefs.instance();
    await prefs.setBool('qoout_onboarding_done', true);
    if (mounted) setState(() => onboardingDone = true);

    // Scheduling the saved reminders can involve many Android alarms.
    // Start it shortly after Home has become visible.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 500), () async {
        try {
          await DhikrNotifications.instance.rescheduleSavedSettings();
          await _refreshFloatingAdhkarQueue();
          await _checkAndNotifyAppUpdate();
        } catch (error, stackTrace) {
          debugPrint('Qoout post-onboarding background setup failed: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) => onboardingDone
      ? MainShell(key: _mainShellKey)
      : OnboardingPage(onApply: _finishIntro);
}

class OnboardingPage extends StatefulWidget {
  final Future<void> Function() onApply;
  const OnboardingPage({super.key, required this.onApply});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const int _permissionsPageIndex = 4;

  final PageController _controller = PageController();
  final GlobalKey<_OnboardingPermissionsPageState> _permissionsKey =
      GlobalKey<_OnboardingPermissionsPageState>();
  int _page = 0;
  bool _applying = false;

  late final Future<void> _defaultsReady;

  @override
  void initState() {
    super.initState();
    _defaultsReady = DhikrNotifications.instance.ensureFirstRunDefaults();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _skipTourToPermissions() async {
    if (_page >= _permissionsPageIndex) return;
    await _controller.animateToPage(
      _permissionsPageIndex,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _handlePrimaryAction() async {
    if (_applying) return;
    if (_page == _permissionsPageIndex) {
      final canContinue =
          await _permissionsKey.currentState?.confirmBeforeContinue() ?? false;
      if (!canContinue || !mounted) return;
      await _applyAndContinue();
      return;
    }
    await _controller.nextPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _backFromPermissions() async {
    if (_page != _permissionsPageIndex) return;
    await _controller.previousPage(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _applyAndContinue() async {
    if (_applying) return;
    setState(() => _applying = true);
    try {
      await _defaultsReady;
      await widget.onApply();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEnglish
                  ? 'Could not finish setup: $error'
                  : 'تعذر إكمال الإعداد: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Widget _featurePage({
    required IconData icon,
    required String titleAr,
    required String titleEn,
    required String descriptionAr,
    required String descriptionEn,
    required List<(IconData, String, String)> features,
  }) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              color: const Color(0xFFE9F2EC),
              borderRadius: BorderRadius.circular(34),
            ),
            child: Icon(icon, size: 58, color: appPalette.icon),
          ),
          const SizedBox(height: 28),
          Text(
            isEnglish ? titleEn : titleAr,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w900,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 13),
          Text(
            isEnglish ? descriptionEn : descriptionAr,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.8,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 26),
          ...features.map(
            (feature) => Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: Theme.of(context).dividerColor.withValues(alpha: .28),
                ),
              ),
              child: Row(
                children: [
                  Icon(feature.$1, color: appPalette.icon, size: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      isEnglish ? feature.$3 : feature.$2,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final en = isEnglish;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 22),
          child: Column(
            children: [
              SizedBox(
                height: 42,
                child: Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: _page < _permissionsPageIndex
                      ? TextButton(
                          onPressed: _skipTourToPermissions,
                          child: Text(en ? 'Skip tour' : 'تخطي الشرح'),
                        )
                      : _page == _permissionsPageIndex
                          ? Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                onPressed: _backFromPermissions,
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 18,
                                ),
                                label: Text(en ? 'Back' : 'رجوع'),
                              ),
                            )
                          : const SizedBox.shrink(),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  // Keep the permissions checkpoint from being swiped past.
                  physics: _page == _permissionsPageIndex
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: 5,
                  onPageChanged: (value) => setState(() => _page = value),
                  itemBuilder: (context, index) {
                    if (index == _permissionsPageIndex) {
                      return _OnboardingPermissionsPage(key: _permissionsKey);
                    }
                    return _buildFeaturePageByIndex(context, index);
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: _page == index ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color:
                          _page == index ? green : green.withValues(alpha: .25),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  onPressed: _applying ? null : _handlePrimaryAction,
                  icon: _page == _permissionsPageIndex
                      ? (_applying
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline_rounded))
                      : const Icon(Icons.arrow_forward_rounded),
                  label: Text(
                    _applying
                        ? tr('جارٍ تطبيق الإعدادات...', 'Applying settings…')
                        : _page == _permissionsPageIndex
                            ? tr('تأكيد ومتابعة', 'Confirm & continue')
                            : tr('التالي', 'Next'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeaturePageByIndex(BuildContext context, int index) {
    switch (index) {
      case 0:
        return _featurePage(
          icon: Icons.wb_sunny_outlined,
          titleAr: 'أذكارك في روتين يومك',
          titleEn: 'Dhikr in your daily routine',
          descriptionAr:
              'اجعل الذكر رفيق يومك، وتصفّح الأذكار في تجربة بسيطة ومريحة.',
          descriptionEn:
              'Make remembrance part of your day with a calm and simple experience.',
          features: [
            (
              Icons.wb_sunny_outlined,
              'أذكار الصباح والمساء',
              'Morning and evening adhkar',
            ),
            (
              Icons.menu_book_outlined,
              'أذكار من السنة وأذكار ما بعد الصلاة',
              'Sunnah and after-prayer adhkar',
            ),
            (
              Icons.edit_note_rounded,
              'أضف أذكارك الخاصة وتابع تقدمك',
              'Add your own adhkar and track your progress',
            ),
          ],
        );
      case 1:
        return _featurePage(
          icon: Icons.auto_stories_rounded,
          titleAr: 'الحديث والدعاء',
          titleEn: 'Hadith and duas',
          descriptionAr:
              'مكتبة للأحاديث النبوية وشروحها، ومكتبة أدعية مرتبة في أبواب تسهّل عليك الوصول لما تبحث عنه.',
          descriptionEn:
              'Explore Prophetic hadiths and their explanations, alongside a dua library organized into helpful chapters.',
          features: [
            (
              Icons.menu_book_rounded,
              'تصفّح الأحاديث وابحث داخل الكتب',
              'Browse hadiths and search within books',
            ),
            (
              Icons.favorite_border_rounded,
              'اكتشف الأدعية حسب الأبواب وابحث عنها',
              'Explore duas by chapter and search them',
            ),
          ],
        );
      case 2:
        return _featurePage(
          icon: Icons.mosque_rounded,
          titleAr: 'القبلة ومواقيت الصلاة',
          titleEn: 'Qibla and prayer times',
          descriptionAr:
              'اعرف اتجاه القبلة ومواقيت الصلاة حسب موقعك، مع إمكانية ضبط فروق التوقيت يدويًا.',
          descriptionEn:
              'Find the Qibla and local prayer times, with optional manual minute adjustments.',
          features: [
            (
              Icons.explore_rounded,
              'اتجاه القبلة باستخدام مستشعرات الهاتف',
              'Qibla direction using your phone sensors',
            ),
            (
              Icons.schedule_rounded,
              'مواقيت الصلاة والتنبيه المرتبط بها',
              'Prayer times and related reminders',
            ),
          ],
        );
      default:
        return _featurePage(
          icon: Icons.tune_rounded,
          titleAr: 'تجربة تناسبك',
          titleEn: 'An experience made for you',
          descriptionAr:
              'اختر العربية أو الإنجليزية، وبدّل بين الوضع الفاتح والليلي، واضبط التنبيهات بالطريقة التي تناسب يومك.',
          descriptionEn:
              'Choose Arabic or English, switch between light and dark themes, and tailor reminders to your day.',
          features: [
            (
              Icons.language_rounded,
              'واجهة عربية وإنجليزية',
              'Arabic and English interface',
            ),
            (
              Icons.dark_mode_outlined,
              'وضع فاتح ووضع ليلي',
              'Light and dark themes',
            ),
            (
              Icons.notifications_active_outlined,
              'تنبيهات قابلة للتخصيص',
              'Customizable reminders',
            ),
          ],
        );
    }
  }
}

class _OnboardingPermissionsPage extends StatefulWidget {
  const _OnboardingPermissionsPage({super.key});

  @override
  State<_OnboardingPermissionsPage> createState() =>
      _OnboardingPermissionsPageState();
}

class _OnboardingPermissionsPageState extends State<_OnboardingPermissionsPage>
    with WidgetsBindingObserver {
  static const MethodChannel _channel = MethodChannel('com.qoout/background');
  Map<String, dynamic> _status = const {};
  LocationPermission _locationPermission = LocationPermission.denied;
  bool _loading = true;
  String? _busyKey;

  bool get _notificationsEnabled => _status['notificationsEnabled'] == true;
  bool get _exactAlarmsEnabled => _status['exactAlarmsAllowed'] == true;
  bool get _backgroundReady =>
      _status['backgroundRestricted'] != true &&
      _status['batteryOptimizationExempt'] == true;
  bool get _locationEnabled =>
      _locationPermission == LocationPermission.whileInUse ||
      _locationPermission == LocationPermission.always;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final status = await _channel.invokeMapMethod<String, dynamic>(
        'getBackgroundStatus',
      );
      await DhikrNotifications.instance.refreshExactAlarmPermission();
      final location = await Geolocator.checkPermission();
      if (!mounted) return;
      setState(() {
        _status = status ?? const {};
        _locationPermission = location;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  /// Blocks the onboarding step until all required capabilities are active,
  /// while still allowing an informed user override.
  Future<bool> confirmBeforeContinue() async {
    if (_loading) await _refresh();
    if (!mounted) return false;

    final missing = <String>[];
    if (!_notificationsEnabled) {
      missing.add(tr('الإشعارات', 'Notifications'));
    }
    if (!_exactAlarmsEnabled) {
      missing.add(tr('المنبهات الدقيقة', 'Exact alarms'));
    }
    if (!_locationEnabled) {
      missing.add(tr('إذن الموقع', 'Location permission'));
    }
    if (!_backgroundReady) {
      missing.add(
        tr(
          'السماح بالعمل دون قيود في الخلفية',
          'Unrestricted background operation',
        ),
      );
    }
    if (missing.isEmpty) return true;

    final proceedAnyway = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Colors.orange,
          size: 34,
        ),
        title: Text(
          tr('بعض الأذونات غير مفعّلة', 'Some permissions are still disabled'),
        ),
        content: Text(
          tr(
            'الأذونات التالية غير مفعّلة: ${missing.join('، ')}. قد لا يعمل قُوت بكامل كفاءته، وقد تتأخر أو لا تصل تنبيهات الأذكار والأذان، كما قد لا تتوفر مواقيت الصلاة حسب موقعك. يمكنك الرجوع وتفعيلها، أو المتابعة رغم ذلك.',
            'These items are not enabled: ${missing.join(', ')}. Qoout may not work at full capacity: prayer and dhikr reminders may be delayed or not arrive, and local prayer times may be unavailable. You can go back and enable them, or continue anyway.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              tr('العودة لتفعيل الأذونات', 'Go back and enable them'),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(tr('تأكيد ومتابعة', 'Confirm & continue')),
          ),
        ],
      ),
    );
    return proceedAnyway == true;
  }

  Future<void> _run(String key, Future<void> Function() action) async {
    if (_busyKey != null) return;
    setState(() => _busyKey = key);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEnglish
                  ? 'Could not update permission: $error'
                  : 'تعذر تحديث الإذن: $error',
            ),
          ),
        );
      }
    } finally {
      await _refresh();
      if (mounted) setState(() => _busyKey = null);
    }
  }

  Future<void> _requestNotifications() async {
    await _run('notifications', () async {
      final granted = await DhikrNotifications.instance.requestPermission();
      if (!granted) {
        await _channel.invokeMethod<void>('openNotificationSettings');
      }
    });
  }

  Future<void> _requestExactAlarms() async {
    await _run(
      'exact',
      () => _channel.invokeMethod<void>('openExactAlarmSettings'),
    );
  }

  Future<void> _requestLocation() async {
    await _run('location', () async {
      if (!await ensureDeviceLocationEnabled()) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
      }
    });
  }

  Future<void> _openBackgroundSettings() async {
    await _run(
      'background',
      () => _channel.invokeMethod<void>('openAppBatterySettings'),
    );
  }

  Widget _permissionCard({
    required String keyName,
    required IconData icon,
    required String titleAr,
    required String titleEn,
    required String detailAr,
    required String detailEn,
    required bool enabled,
    required String actionAr,
    required String actionEn,
    required VoidCallback onAction,
  }) {
    final colors = Theme.of(context).colorScheme;
    final busy = _busyKey == keyName;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: Theme.of(context).dividerColor.withValues(alpha: .35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, color: appPalette.icon),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEnglish ? titleEn : titleAr,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isEnglish ? detailEn : detailAr,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                Checkbox(
                  value: enabled,
                  onChanged: enabled ? null : (_) => onAction(),
                ),
              ],
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: busy ? null : onAction,
                icon: busy
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        enabled
                            ? Icons.settings_outlined
                            : Icons.check_circle_outline_rounded,
                        size: 17,
                      ),
                label: Text(isEnglish ? actionEn : actionAr),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 84,
            height: 84,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Icon(
              Icons.verified_user_outlined,
              size: 43,
              color: appPalette.icon,
            ),
          ),
          Text(
            tr(
              'الأذونات والتشغيل في الخلفية',
              'Permissions & background operation',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'فعّل الأذونات المطلوبة قبل بدء استخدام قُوت لضمان وصول التنبيهات والأذان وحساب مواقيت الصلاة. لن تنتقل للخطوة التالية قبل تفعيلها، ويمكنك اختيار المتابعة رغم ذلك بعد قراءة التحذير.',
              'Review the permissions needed for reminders and adhan to arrive on time. Tap an item to enable it or open its settings. You can return here later.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              height: 1.6,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 18),
          _permissionCard(
            keyName: 'notifications',
            icon: Icons.notifications_active_outlined,
            titleAr: 'السماح بالإشعارات',
            titleEn: 'Allow notifications',
            detailAr: 'مطلوب لإظهار تنبيهات الأذكار والأذان على الهاتف.',
            detailEn: 'Required to show dhikr reminders and prayer alerts.',
            enabled: _notificationsEnabled,
            actionAr:
                _notificationsEnabled ? 'إعدادات الإشعارات' : 'تفعيل الإشعارات',
            actionEn: _notificationsEnabled
                ? 'Notification settings'
                : 'Enable notifications',
            onAction: _notificationsEnabled
                ? () => _run(
                      'notifications',
                      () => _channel
                          .invokeMethod<void>('openNotificationSettings'),
                    )
                : _requestNotifications,
          ),
          _permissionCard(
            keyName: 'exact',
            icon: Icons.alarm_on_outlined,
            titleAr: 'المنبهات الدقيقة',
            titleEn: 'Exact alarms',
            detailAr: 'تساعد على تشغيل الأذان والتنبيهات في الوقت المحدد بدقة.',
            detailEn:
                'Helps prayer alerts and reminders fire at their selected times.',
            enabled: _exactAlarmsEnabled,
            actionAr: _exactAlarmsEnabled
                ? 'مراجعة الإعداد'
                : 'السماح بالمنبهات الدقيقة',
            actionEn:
                _exactAlarmsEnabled ? 'Review setting' : 'Allow exact alarms',
            onAction: _requestExactAlarms,
          ),
          _permissionCard(
            keyName: 'location',
            icon: Icons.location_on_outlined,
            titleAr: 'الموقع أثناء استخدام التطبيق',
            titleEn: 'Location while using the app',
            detailAr:
                'لحساب مواقيت الصلاة وجدولة التنبيهات المرتبطة بها. يمكنك استخدام التطبيق بدونه لكن لن تتوفر المواقيت المحلية.',
            detailEn:
                'Used for local prayer times and prayer-related reminders. The app can run without it, but local times will be unavailable.',
            enabled: _locationEnabled,
            actionAr:
                _locationEnabled ? 'إعدادات الموقع' : 'السماح بالوصول للموقع',
            actionEn: _locationEnabled
                ? 'Location settings'
                : 'Allow location access',
            onAction: _requestLocation,
          ),
          _permissionCard(
            keyName: 'background',
            icon: Icons.battery_saver_outlined,
            titleAr: 'السماح بالعمل في الخلفية',
            titleEn: 'Allow background operation',
            detailAr:
                'افتح إعدادات البطارية واجعل قُوت بلا قيود، وفعّل التشغيل التلقائي إن كان متاحًا في هاتفك.',
            detailEn:
                'Open battery settings, set Qoout to Unrestricted, and enable Auto-start if your phone offers it.',
            enabled: _backgroundReady,
            actionAr: _backgroundReady
                ? 'مراجعة إعدادات البطارية'
                : 'فتح إعدادات البطارية',
            actionEn: _backgroundReady
                ? 'Review battery settings'
                : 'Open battery settings',
            onAction: _openBackgroundSettings,
          ),
          const SizedBox(height: 8),
          Text(
            tr(
              'ملاحظة: بعض الهواتف، مثل أجهزة شاومي، تحتوي على إعداد مستقل للتشغيل التلقائي. لا يستطيع التطبيق تغييره بنفسه؛ فعّله يدويًا إذا ظهر ضمن إعدادات البطارية أو التطبيقات.',
              'Note: Some phones, including Xiaomi devices, have a separate Auto-start setting. The app cannot change it directly; enable it manually if it appears in battery or app settings.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 11,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController _tabAnimation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  )..value = 1;
  final _tabScrolls = List.generate(5, (_) => ScrollController(keepScrollOffset: false));
  bool _changingTab = false;
  Timer? _tabInputTimer;
  int index = 2;
  double _horizontalDragDistance = 0;
  late final List<Widget?> _pages = List<Widget?>.filled(5, null);

  void _onNavigationDragStart(DragStartDetails details) {
    _horizontalDragDistance = 0;
  }

  void _onNavigationDragUpdate(DragUpdateDetails details) {
    _horizontalDragDistance += details.primaryDelta ?? 0;
  }

  void _onNavigationDragEnd(DragEndDetails details) {
    final distance = _horizontalDragDistance;
    _horizontalDragDistance = 0;
    if (distance.abs() < 72) return;
    // The bar keeps Quran on the physical right in both app languages.
    final advance = distance > 0;
    final target = advance ? index + 1 : index - 1;
    if (target >= 0 && target < _pages.length) _navigateTo(target);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pages[2] = HomePage(onNavigate: _navigateTo);
    DhikrNotifications.instance.setNotificationTapHandler(
      _handleNotificationDestination,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_consumeNativeNotificationDestination());
    });
  }

  @override
  void dispose() {
    _tabInputTimer?.cancel();
    for (final scroll in _tabScrolls) { scroll.dispose(); }
    _tabAnimation.dispose();
    WidgetsBinding.instance.removeObserver(this);
    DhikrNotifications.instance.setNotificationTapHandler(null);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_consumeNativeNotificationDestination());
    }
  }

  Future<void> _consumeNativeNotificationDestination() async {
    try {
      final destination = await _qooutNotificationNavigationChannel
          .invokeMethod<String>('consumeDestination');
      if (mounted && destination != null && destination.isNotEmpty) {
        _handleNotificationDestination(destination);
      }
    } on PlatformException catch (error) {
      debugPrint(
        'Could not read native notification destination: ${error.message}',
      );
    } on MissingPluginException {
      // Native route handoff is Android-only; plugin notifications still route.
    }
  }

  void _handleNotificationDestination(String destination) {
    if (!mounted) return;
    String? dhikrTitle;
    switch (destination) {
      case 'dhikr_morning':
        dhikrTitle = 'أذكار الصباح';
        break;
      case 'dhikr_evening':
        dhikrTitle = 'أذكار المساء';
        break;
      case 'dhikr':
        Navigator.of(context).popUntil((route) => route.isFirst);
        _navigateTo(1);
        return;
      case 'prayer':
        Navigator.of(context).popUntil((route) => route.isFirst);
        _navigateTo(3);
        return;
      case 'quran_khatma':
        Navigator.of(context).popUntil((route) => route.isFirst);
        _navigateTo(2);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openQuran(drawerTab: 1);
        });
        return;
      case 'app_update':
        Navigator.of(context).popUntil((route) => route.isFirst);
        _navigateTo(4);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.of(context)
                .push(FastPageRoute(builder: (_) => const UpdateCenterPage()));
          }
        });
        return;
      case 'home':
      default:
        // Unknown/future reminders safely open the home screen.
        Navigator.of(context).popUntil((route) => route.isFirst);
        _navigateTo(2);
        return;
    }

    Navigator.of(context).popUntil((route) => route.isFirst);
    _navigateTo(1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && dhikrTitle != null) {
        openDhikrCollection(context, dhikrTitle);
      }
    });
  }

  Widget _createPage(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return const SizedBox
            .shrink(); // Quran opens its existing full-screen reader.
      case 1:
        return const DhikrCategoriesPage();
      case 2:
        return HomePage(onNavigate: _navigateTo);
      case 3:
        return const PrayerPage();
      case 4:
        return const MorePage();
      default:
        return const SizedBox.shrink();
    }
  }

  bool _openingQuran = false;

  void _openQuran({int? drawerTab}) {
    // Keep Quran on its own route so immersive bars, Back and horizontal
    // Mushaf gestures retain their existing behaviour. Other tabs stay mounted.
    if (_openingQuran) return;
    _openingQuran = true;
    Navigator.of(context)
        .push<QuranReaderExit>(
      FastPageRoute<QuranReaderExit>(
        builder: (_) => QuranHomePage(initialDrawerTab: drawerTab),
      ),
    )
        .then((result) {
      _openingQuran = false;
      // An intentional reader exit selects Home. A route popped by an
      // incoming notification must preserve that notification's destination.
      if (mounted && result == QuranReaderExit.home) _navigateTo(2);
    });
  }

  void _navigateTo(int pageIndex) {
    if (pageIndex < 0 || pageIndex >= _pages.length) return;
    if (pageIndex == 0) {
      _openQuran();
      return;
    }
    if (index == pageIndex) {
      if (_tabScrolls[pageIndex].hasClients) _tabScrolls[pageIndex].jumpTo(0);
      return;
    }
    _tabInputTimer?.cancel();
    _changingTab = true;
    _tabInputTimer = Timer(const Duration(milliseconds: 280), () { if (mounted) setState(() => _changingTab = false); });
    _tabAnimation.forward(from: 0);
    setState(() {
      _pages[pageIndex] ??= _createPage(pageIndex);
      index = pageIndex;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tabScrolls[pageIndex].hasClients) _tabScrolls[pageIndex].jumpTo(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Theme.of(context).colorScheme.surface,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
      child: PopScope<Object?>(
        canPop: index == 2,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && index != 2) _navigateTo(2);
        },
        child: Scaffold(
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: _onNavigationDragStart,
          onHorizontalDragUpdate: _onNavigationDragUpdate,
          onHorizontalDragEnd: _onNavigationDragEnd,
          child: FadeTransition(
            opacity: _tabAnimation.drive(CurveTween(curve: Curves.easeOut)),
            child: IndexedStack(
              index: index,
              children: List<Widget>.generate(_pages.length, (pageIndex) {
                final page = _pages[pageIndex];
                if (page == null) return const SizedBox.shrink();
                return PrimaryScrollController(
                  controller: _tabScrolls[pageIndex],
                  child: Material(color: Theme.of(context).scaffoldBackgroundColor,
                    child: IgnorePointer(ignoring: _changingTab, child: page)),
                );
              }, growable: false),
            ),
          ),
        ),
      ),
      bottomNavigationBar: Directionality(
        textDirection: TextDirection.rtl,
        child: NavigationBar(
          height: 70,
          selectedIndex: index,
          onDestinationSelected: _navigateTo,
          backgroundColor: Theme.of(context).colorScheme.surface,
          indicatorColor:
              Theme.of(context).colorScheme.primary.withValues(alpha: .16),
          destinations: [
            NavigationDestination(
              icon: _NavigationBarIcon(Icons.menu_book_outlined),
              selectedIcon: _NavigationBarIcon(Icons.menu_book),
              label: tr('القرآن', 'Quran'),
            ),
            NavigationDestination(
              icon: _NavigationBarIcon.beads(),
              selectedIcon: _NavigationBarIcon.beads(),
              label: tr('الأذكار', 'Dhikr'),
            ),
            NavigationDestination(
              icon: _NavigationBarIcon(Icons.home_outlined, glyphSize: 30),
              selectedIcon: _NavigationBarIcon(
                Icons.home_rounded,
                glyphSize: 30,
              ),
              label: tr('الرئيسية', 'Home'),
            ),
            NavigationDestination(
              icon: _NavigationBarIcon(Icons.mosque_outlined),
              selectedIcon: _NavigationBarIcon(Icons.mosque),
              label: tr('الصلاة', 'Prayer'),
            ),
            NavigationDestination(
              icon: _NavigationBarIcon(Icons.grid_view_rounded),
              selectedIcon: _NavigationBarIcon(Icons.grid_view),
              label: tr('المزيد', 'More'),
            ),
          ],
        ),
      ),
    )));
  }
}

/// Equal icon boxes keep the bar aligned; Home's smaller intrinsic glyph needs
/// a little extra size to have the same visible weight as the other symbols.
class _NavigationBarIcon extends StatelessWidget {
  const _NavigationBarIcon(this.icon, {this.glyphSize = 28});
  const _NavigationBarIcon.beads()
      : icon = null,
        glyphSize = 26;

  final IconData? icon;
  final double glyphSize;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 30 * .85,
        child: Center(
          child: icon == null
              ? SvgPicture.asset(
                  'assets/icons/prayer_beads.svg',
                  width: glyphSize * .85,
                  height: glyphSize * .85,
                  colorFilter:
                      ColorFilter.mode(appPalette.icon, BlendMode.srcIn),
                )
              : Icon(icon, color: appPalette.icon, size: glyphSize * .85),
        ),
      );
}
