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
                    // Switch inherited colors alongside the dashboard palette.
                    themeAnimationDuration: Duration.zero,
                    themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
                    theme: ThemeData(
                      useMaterial3: true,
                      switchTheme: cleanSwitchTheme(appPalette.icon),
                      scaffoldBackgroundColor: pageBg,
                      colorScheme: ColorScheme.fromSeed(
                        seedColor: green,
                        primary: green,
                        brightness: Brightness.light,
                      ).copyWith(
                        surface: Colors.white,
                        secondary: appPalette.accentOverride == null ? null : appPalette.icon,
                      ),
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
                      ).copyWith(
                        primary: appPalette.accentOverride == null ? null : appPalette.icon,
                        onPrimary: appPalette.accentOverride == null ? null : const Color(0xFF19201C),
                      ),
                      scaffoldBackgroundColor:
                          appPalette.tone(Color(0xFF101713)),
                      dividerColor: appPalette.tone(Color(0xFF26372E)),
                      iconTheme: IconThemeData(color: appPalette.icon),
                      iconButtonTheme: IconButtonThemeData(
                        style: IconButton.styleFrom(
                          foregroundColor: appPalette.icon,
                        ),
                      ),
                      listTileTheme:
                          ListTileThemeData(iconColor: appPalette.icon),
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
                        child: ValueListenableBuilder<bool>(
                          valueListenable: qooutIndicNumerals,
                          child: child,
                          builder: (context, indic, navigator) =>
                              QooutNumeralScope(indic: indic, child: navigator!),
                        ),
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
      await FloatingAdhkarService.rescheduleIfNeeded();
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
  void didChangePlatformBrightness() => _applyAppAppearance();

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
    await _ensureInitialPrayerLocation(context);
    if (!mounted) return;
    // Load audio preferences without creating Android's MediaBrowserService or
    // allocating ExoPlayer on app startup. Some Android 11 / OEM devices have
    // trouble starting an unused media service while navigating. The handler
    // is initialized lazily by the user's first play action instead.
    try { await QuranAudioController.instance.prepare(); }
    catch (error) { debugPrint('Quran audio preferences initialization: $error'); }
    try {
      await DhikrNotifications.instance.initialize();
      await DhikrNotifications.instance.rescheduleSavedSettingsIfNeeded();
      await _refreshFloatingAdhkarQueue();
      unawaited(_warnIfAlarmsWereWiped());
      await _checkAndNotifyAppUpdate();
    } catch (error, stackTrace) {
      debugPrint('Qoout background notification setup failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  /// Show the existing recovery prompt when many saved alarm tokens are missing.
  Future<void> _warnIfAlarmsWereWiped() async {
    if (!Platform.isAndroid) return;
    const channel = MethodChannel('com.qoout/background');
    try {
      final health = await channel.invokeMapMethod<String, dynamic>('getAlarmHealth');
      if (health == null || health['alarmWipeUnacknowledged'] != true) return;
      await channel.invokeMethod<void>('acknowledgeAlarmWipe');
      if (!mounted) return;
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('استعادة منبّهات قُوت', 'Restoring Qoout alarms')),
          content: Text(tr(
            'تعذّر العثور على بعض المنبّهات المحفوظة. افتح إعدادات الهاتف لمراجعة السماح لقُوت بالعمل في الخلفية.',
            'Some saved alarms could not be found. Open phone settings to review background access for Qoout.',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(tr('لاحقًا', 'Later')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(tr('فتح الإعدادات', 'Open settings')),
            ),
          ],
        ),
      );
      if (openSettings == true) {
        final status = await channel.invokeMapMethod<String, dynamic>('getBackgroundStatus');
        if (status?['batteryOptimizationExempt'] != true) {
          await channel.invokeMethod<void>('requestIgnoreBatteryOptimization');
        } else {
          final opened = status?['autostartSettingsAvailable'] == true &&
              await channel.invokeMethod<bool>('openAutostartSettings') == true;
          if (!opened) await channel.invokeMethod<void>('openAppBatterySettings');
        }
      }
    } catch (error) {
      debugPrint('Qoout alarm-health check failed: $error');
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
    if (!prefs.containsKey(_followSystemAppearanceKey)) {
      await prefs.setBool(_followSystemAppearanceKey, true);
    }
    await prefs.setBool('qoout_onboarding_done', true);
    if (mounted) setState(() => onboardingDone = true);

    // Scheduling the saved reminders can involve many Android alarms.
    // Start it shortly after Home has become visible.
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 500), () async {
        try {
          if (!mounted) return;
          await _ensureInitialPrayerLocation(context);
          if (!mounted) return;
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
      case 'calendar':
        Navigator.of(context).popUntil((route) => route.isFirst);
        _navigateTo(2);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.of(context).push(
              FastPageRoute(builder: (_) => const CalendarPage()),
            );
          }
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
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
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
                  child: TickerMode(
                    enabled: pageIndex == index,
                    child: Material(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: IgnorePointer(ignoring: _changingTab, child: page),
                    ),
                  ),
                );
              }, growable: false),
            ),
          ),
        ),
      ),
          // The bar overlays the current tab instead of reserving a solid
          // bottomNavigationBar row (as the Mushaf audio bar does).
          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: QooutFloatingAudioBar(
              onOpenQuran: () => _openQuran(),
              onOpenRadio: (station) => Navigator.of(context).push(
                FastPageRoute<void>(
                  builder: (_) => RadioPlayerDetailsPage(station: station),
                ),
              ),
            ),
          ),
        ],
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
                  icon: QooutAyahIcon(color: appPalette.icon, size: 24 * (65 / 69)),
                  selectedIcon: QooutAyahIcon(
                    color: appPalette.icon,
                    size: 24 * (65 / 69),
                    filled: true,
                  ),
                  label: tr('القرآن', 'Quran'),
                ),
                NavigationDestination(
                  icon: _NavigationBarIcon.beads(),
                  selectedIcon: _NavigationBarIcon.beads(filled: true),
                  label: tr('الأذكار', 'Dhikr'),
                ),
                NavigationDestination(
                  icon: _NavigationBarIcon.home(Icons.home_outlined),
                  selectedIcon: _NavigationBarIcon.home(Icons.home_rounded),
                  label: tr('الرئيسية', 'Home'),
                ),
                NavigationDestination(
                  icon: _NavigationBarIcon(Icons.mosque_outlined),
                  selectedIcon: _NavigationBarIcon(Icons.mosque),
                  label: tr('الصلاة', 'Prayer'),
                ),
                NavigationDestination(
                  icon: _NavigationGridIcon(filled: false),
                  selectedIcon: _NavigationGridIcon(filled: true),
                  label: tr('المزيد', 'More'),
                ),
              ],
            ),
          ),
    )));
  }
}

/// Keep the icon centers aligned and match the visible prayer glyph size.
class _NavigationBarIcon extends StatelessWidget {
  const _NavigationBarIcon(this.icon) : glyphSize = 28, filled = false;
  const _NavigationBarIcon.home(this.icon)
      : glyphSize = 30 * (65 / 60),
        filled = false;
  const _NavigationBarIcon.beads({this.filled = false})
      : icon = null,
        glyphSize = 26 * (65 / 62);

  final IconData? icon;
  final double glyphSize;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final size = glyphSize * .85;
    return SizedBox.square(
      dimension: 25.5,
      child: OverflowBox(
        minWidth: size,
        maxWidth: size,
        minHeight: size,
        maxHeight: size,
        child: icon == null
            ? QooutIslamIcon(
                filled ? 'prayer-beads-filled' : 'prayer-beads',
                color: appPalette.icon,
                size: size,
              )
            : Icon(icon, color: appPalette.icon, size: size),
      ),
    );
  }
}

class _NavigationGridIcon extends StatelessWidget {
  const _NavigationGridIcon({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    final color = appPalette.icon;
    final cell = SizedBox.square(
      dimension: 8,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: filled ? color : null,
          border: Border.all(color: color, width: 1.5),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [cell, const SizedBox(width: 3), cell],
    );
    return SizedBox.square(
      dimension: 25.5,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [row, const SizedBox(height: 3), row],
      ),
    );
  }
}
