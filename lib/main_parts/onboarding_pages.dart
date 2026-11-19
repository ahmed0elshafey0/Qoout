part of '../main.dart';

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
