part of '../main.dart';

void openQiblaScreen(BuildContext context) {
  Navigator.of(context).push(FastPageRoute(
    builder: (_) => Scaffold(
      appBar: AppBar(title: Text(tr('القبلة', 'Qibla'))),
      body: const SafeArea(child: QiblaPage()),
    ),
  ));
}


class QiblaPage extends StatefulWidget {
  final bool isActive;
  const QiblaPage({super.key, this.isActive = true});
  @override
  State<QiblaPage> createState() => _QiblaPageState();
}

class _QiblaPageState extends State<QiblaPage> {
  double? _qiblaDirection;
  final ValueNotifier<({double? heading, bool aligned})> _compassState =
      ValueNotifier<({double? heading, bool aligned})>((heading: null, aligned: false));
  double? _latitude;
  double? _longitude;
  String? _locationLabel;
  bool _loading = false;
  String? _error;
  StreamSubscription<CompassEvent>? _compassSubscription;

  @override
  void initState() {
    super.initState();
    appLanguage.addListener(_onAppLanguageChanged);
    if (widget.isActive) _startCompassListening();
    unawaited(_loadSavedLocation());
  }

  @override
  void didUpdateWidget(covariant QiblaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive == widget.isActive) return;
    if (widget.isActive) {
      _startCompassListening();
      _syncCompassAlignment();
    } else {
      _stopCompassListening();
    }
  }

  void _startCompassListening() {
    if (_compassSubscription != null) return;
    _compassSubscription = FlutterCompass.events?.listen(_onCompassChanged);
  }

  void _stopCompassListening() {
    _compassSubscription?.cancel();
    _compassSubscription = null;
    final heading = _compassState.value.heading;
    _compassState.value = (heading: heading, aligned: false);
  }

  @override
  void dispose() {
    appLanguage.removeListener(_onAppLanguageChanged);
    _stopCompassListening();
    _compassState.dispose();
    super.dispose();
  }

  void _onCompassChanged(CompassEvent event) {
    final heading = event.heading;
    if (!mounted || !widget.isActive || heading == null) return;

    final wasAligned = _compassState.value.aligned;
    var isAligned = wasAligned;
    final direction = _qiblaDirection;
    if (direction == null) {
      isAligned = false;
    } else {
      final error = (((direction - heading + 540) % 360) - 180).abs();
      // Hysteresis (enter at 5°, leave after 7°) prevents compass noise from
      // repeatedly triggering the success vibration near the threshold.
      if (!wasAligned && error <= 5.0) {
        isAligned = true;
        unawaited(_qooutHaptic('qiblaAligned'));
      } else if (wasAligned && error > 7.0) {
        isAligned = false;
      }
    }
    _compassState.value = (heading: heading, aligned: isAligned);
  }

  void _syncCompassAlignment() {
    final previous = _compassState.value;
    final heading = previous.heading;
    final direction = _qiblaDirection;
    final aligned = direction != null && heading != null &&
        (((direction - heading + 540) % 360) - 180).abs() <= 5.0;
    // The bearing may arrive after the first compass event. In that case the
    // alignment edge is detected here instead of waiting for another heading.
    if (widget.isActive && !previous.aligned && aligned) {
      unawaited(_qooutHaptic('qiblaAligned'));
    }
    _compassState.value = (heading: heading, aligned: aligned);
  }

  void _onAppLanguageChanged() {
    if (!mounted) return;
    setState(() {});
    final latitude = _latitude;
    final longitude = _longitude;
    if (latitude != null && longitude != null) {
      unawaited(_resolveLocationLabel(latitude, longitude));
    }
  }

  Future<void> _loadSavedLocation() async {
    try {
      final prefs = await QoootPrefs.instance();
      final latitude = prefs.getDouble('prayer_latitude');
      final longitude = prefs.getDouble('prayer_longitude');
      if (latitude == null || longitude == null || !mounted) return;
      setState(() {
        _latitude = latitude;
        _longitude = longitude;
        _qiblaDirection = Qibla(Coordinates(latitude, longitude)).direction;
      });
      _syncCompassAlignment();
      await _resolveLocationLabel(latitude, longitude);
    } catch (_) {
      // The user can still request a fresh GPS fix from the button.
    }
  }

  Future<void> _resolveLocationLabel(double latitude, double longitude) async {
    String label = isEnglish ? 'Current location' : 'موقعي الحالي';
    try {
      final marks = await _placemarksInAppLanguage(latitude, longitude);
      if (marks.isNotEmpty) {
        final place = marks.first;
        final parts = <String?>[
          place.locality,
          place.subAdministrativeArea,
          place.administrativeArea,
          place.country,
        ].whereType<String>().map((part) => part.trim()).where((part) => part.isNotEmpty).toList();
        if (parts.isNotEmpty) {
          label = parts.toSet().join(isEnglish ? ', ' : '، ');
        }
      }
    } catch (_) {
      // Keep the localized "Current location" fallback if reverse geocoding is unavailable.
    }
    if (mounted) setState(() => _locationLabel = label);
  }

  Future<void> _locate() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    var hasUsableCachedFix = false;
    try {
      final enabled = await ensureDeviceLocationEnabled();
      if (!mounted) return;
      if (!enabled) {
        setState(() { _loading = false; _error = tr('يرجى تفعيل خدمة الموقع (GPS) من إعدادات الهاتف.'); });
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception(tr('يلزم السماح للتطبيق بالوصول إلى الموقع لتحديد اتجاه القبلة.'));
      }

      // Show a recent cached fix immediately instead of making the user wait
      // for a cold GPS lock. A fresh fix is still requested right afterwards.
      try {
        final cached = await Geolocator.getLastKnownPosition();
        final cachedAge = cached == null ? null : DateTime.now().difference(cached.timestamp);
        if (cached != null && cachedAge != null && cachedAge >= Duration.zero &&
            cachedAge < const Duration(hours: 24) && cached.accuracy <= 3000) {
          hasUsableCachedFix = true;
          await _applyQiblaPosition(cached.latitude, cached.longitude, updateReminders: false);
        }
      } catch (_) {
        // Cached location is an optimization only; continue with a live fix.
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
      await _applyQiblaPosition(position.latitude, position.longitude, updateReminders: true);
      if (!mounted) return;
      setState(() { _loading = false; _error = null; });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // Keep the cached location visible if the live GPS fix times out.
        _error = hasUsableCachedFix
            ? null
            : e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _applyQiblaPosition(
    double latitude,
    double longitude, {
    required bool updateReminders,
  }) async {
    final direction = Qibla(Coordinates(latitude, longitude)).direction;
    final prefs = await QoootPrefs.instance();
    await prefs.setDouble('prayer_latitude', latitude);
    await prefs.setDouble('prayer_longitude', longitude);
    appPrayerCoordinates.value = (latitude: latitude, longitude: longitude);
    if (updateReminders) {
      unawaited(DhikrNotifications.instance.schedulePrayerReminders(latitude, longitude).catchError((_) {}));
    }
    if (!mounted) return;
    setState(() {
      _latitude = latitude;
      _longitude = longitude;
      _qiblaDirection = direction;
    });
    _syncCompassAlignment();
    unawaited(_resolveLocationLabel(latitude, longitude));
  }

  @override
  Widget build(BuildContext context) {
    final direction = _qiblaDirection;
    final hasLocation = _latitude != null && _longitude != null;
    return Padding(padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageTitle(title: tr('اتجاه القبلة'), subtitle: tr('استقبل قبلتك أينما كنت')),
      const Spacer(),
      ValueListenableBuilder<({double? heading, bool aligned})>(
        valueListenable: _compassState,
        builder: (context, compass, _) {
          final heading = compass.heading;
          final qiblaAligned = compass.aligned;
          final relative = direction != null && heading != null
              ? (direction - heading) * math.pi / 180
              : 0.0;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.translate(
                offset: const Offset(0, -14),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Center(
                    key: ValueKey<bool>(qiblaAligned),
                    child: _KaabaAlignmentIndicator(
                      aligned: qiblaAligned,
                      available: direction != null && heading != null,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(child: Container(width: 250, height: 250, decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).colorScheme.surface, border: Border.all(color: const Color(0xFFE2E9E3), width: 9), boxShadow: [BoxShadow(color: green.withValues(alpha: .07), blurRadius: 25)]),
                child: Stack(alignment: Alignment.center, children: [
                  Positioned(top: 16, child: Text(isEnglish ? 'N' : 'ق', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.bold))),
                  if (direction != null && heading != null)
                    Transform.rotate(angle: relative, child: Icon(Icons.navigation_rounded, size: 105, color: appPalette.icon))
                  else
                    Icon(Icons.explore_outlined, size: 100, color: appPalette.icon),
                  Positioned(bottom: 20, child: Text(tr('اتجاه القبلة'), style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold))),
                ]))),
              const SizedBox(height: 28),
              Center(child: Text(direction == null ? '— —°' : '${direction.toStringAsFixed(1)}°', style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface))),
              const SizedBox(height: 8),
              Center(child: Text(direction == null ? tr('حدّد موقعك لمعرفة اتجاه القبلة') : heading == null ? tr('تم تحديد القبلة؛ تعذّر قراءة مستشعر البوصلة') : tr('اتجه نحو السهم مع تحريك الهاتف ببطء'), textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12))),
            ],
          );
        },
      ),
      if (_locationLabel != null) ...[
        const SizedBox(height: 9),
        Center(child: Text(
          '${tr('الموقع الحالي', 'Current location')}: $_locationLabel',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11),
        )),
      ],
      if (_error != null) ...[const SizedBox(height: 8), Center(child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: Colors.red, fontSize: 12)))],
      const Spacer(),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: _loading ? null : _locate,
        icon: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.my_location),
        label: Text(_loading ? tr('جارٍ تحديد الموقع…') : hasLocation ? tr('موقعي الحالي', 'Current location') : tr('تحديد موقعي')),
        style: FilledButton.styleFrom(backgroundColor: (!appPalette.dark && appPalette.light == 'gold') ? appPalette.icon : green, padding: const EdgeInsets.all(15)),
      )),
    ]));
  }
}


class _KaabaAlignmentIndicator extends StatelessWidget {
  final bool aligned;
  final bool available;
  const _KaabaAlignmentIndicator({required this.aligned, required this.available});

  @override
  Widget build(BuildContext context) {
    final lit = aligned && available;
    return SizedBox(
      width: 50,
      height: 50,
      child: SvgPicture.asset(
        'assets/kaaba.svg',
        width: 50,
        height: 50,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(
          // Match the cyan icon accent exactly when the Qibla is aligned.
          lit ? ((appPalette.cyan || (!appPalette.dark && appPalette.light == 'gold')) ? appPalette.icon : const Color(0xFF006C42)) : const Color(0xFF9AA29D),
          BlendMode.srcIn,
        ),
      ),
    );
  }
}
