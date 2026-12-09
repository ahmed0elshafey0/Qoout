part of '../main.dart';

class DhikrCategoriesPage extends StatefulWidget {
  const DhikrCategoriesPage({super.key});
  @override
  State<DhikrCategoriesPage> createState() => _DhikrCategoriesPageState();
}

class _DhikrCategoriesPageState extends State<DhikrCategoriesPage>
    with WidgetsBindingObserver {
  Timer? _refresh;
  String? _suggestedTitle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    appPrayerCoordinates.addListener(_updateSuggestion);
    PrayerTimeAdjustments.offsets.addListener(_updateSuggestion);
    PrayerTimeAdjustments.globalOffsetMinutes.addListener(_updateSuggestion);
    _updateSuggestion();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    appPrayerCoordinates.removeListener(_updateSuggestion);
    PrayerTimeAdjustments.offsets.removeListener(_updateSuggestion);
    PrayerTimeAdjustments.globalOffsetMinutes.removeListener(_updateSuggestion);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _updateSuggestion();
    } else {
      _refresh?.cancel();
    }
  }

  void _updateSuggestion() {
    _refresh?.cancel();
    final now = DateTime.now();
    final title = _suggestionAt(now);
    if (title != _suggestedTitle) setState(() => _suggestedTitle = title);
    const minuteMs = Duration.millisecondsPerMinute;
    final delay = minuteMs - now.millisecondsSinceEpoch % minuteMs;
    _refresh = Timer(Duration(milliseconds: delay), _updateSuggestion);
  }

  String? _suggestionAt(DateTime now) {
    final location = appPrayerCoordinates.value;
    if (location == null) return null;
    final coordinates = Coordinates(location.latitude, location.longitude);
    final today = _adjustedDhikrPrayerTimes(coordinates, now);
    final yesterday = _adjustedDhikrPrayerTimes(
      coordinates,
      DateTime(now.year, now.month, now.day - 1),
    );
    const afterPrayer = Duration(minutes: 30);
    if ([...today, ...yesterday].any((prayer) =>
        !now.isBefore(prayer.$2) && now.isBefore(prayer.$2.add(afterPrayer)))) {
      return 'أذكار وأدعية بعد الصلاة';
    }
    if (!now.isBefore(today[0].$2) && now.isBefore(today[1].$2)) {
      return 'أذكار الصباح';
    }
    final midnight = DateTime(now.year, now.month, now.day + 1);
    if (!now.isBefore(today[2].$2) && now.isBefore(midnight)) {
      return 'أذكار المساء';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: appLanguage,
    builder: (context, _, __) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final iconBackground = isDark ? appPalette.tone(Color(0xFF263C30)) : const Color(0xFFE9F2EC);
      final iconForeground = isDark ? const Color(0xFFD9C49A) : green;
      final suggestedTitle = _suggestedTitle;
      return ListView(padding: const EdgeInsets.all(20), children: [
        PageTitle(title: tr('الأذكار'), subtitle: tr('موضعك اليومي للذكر والطمأنينة')),
        if (suggestedTitle != null) ...[
          const SizedBox(height: 16),
          Material(
            color: isDark ? appPalette.tone(Color(0xFF1C3026)) : const Color(0xFFEAF2ED),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _push(context, suggestedTitle),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: isDark ? appPalette.tone(Color(0xFF294334)) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      switch (suggestedTitle) {
                        'أذكار الصباح' => Icons.wb_sunny_outlined,
                        'أذكار المساء' => Icons.nightlight_outlined,
                        _ => Icons.mosque_outlined,
                      },
                      color: appPalette.icon,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('اقتراح مناسب الآن'), style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      )),
                      const SizedBox(height: 3),
                      Text(tr(suggestedTitle), style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      )),
                    ],
                  )),
                  Icon(Icons.arrow_forward_ios_rounded, size: 16, color: appPalette.icon),
                ]),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FeatureCard(horizontal: true, icon: Icons.wb_sunny_outlined, title: tr('أذكار الصباح'), detail: tr('أذكار تبدأ بها يومك'), color: const Color(0xFFE9F2EC), iconBackgroundColor: iconBackground, iconColor: iconForeground, onTap: () => _push(context, 'أذكار الصباح')),
        const SizedBox(height: 12),
        FeatureCard(horizontal: true, icon: Icons.nightlight_outlined, title: tr('أذكار المساء'), detail: tr('أذكار تختم بها يومك'), color: const Color(0xFFE9F2EC), iconBackgroundColor: iconBackground, iconColor: iconForeground, onTap: () => _push(context, 'أذكار المساء')),
        const SizedBox(height: 12),
        FeatureCard(horizontal: true, icon: Icons.fingerprint_rounded, islamIcon: 'prayer-beads', title: tr('تسابيح', 'Tasbih'), detail: tr('تسابيح نبوية مع عداد للجلسة وإجمالي محفوظ', 'Prophetic remembrances with session and lifetime counters'), color: const Color(0xFFE9F2EC), iconBackgroundColor: iconBackground, iconColor: iconForeground, onTap: () => _push(context, 'تسابيح')),
        const SizedBox(height: 12),
        FeatureCard(horizontal: true, icon: Icons.auto_stories, islamIcon: 'hadith-book', title: tr('أذكار من السنة'), detail: tr('الأذكار الواردة عن النبي ﷺ'), color: const Color(0xFFE9F2EC), iconBackgroundColor: iconBackground, iconColor: iconForeground, onTap: () => _push(context, 'أذكار من السنة')),
        const SizedBox(height: 12),
        FeatureCard(horizontal: true, icon: Icons.mosque_outlined, islamIcon: 'dua-sitting', title: tr('أذكار وأدعية بعد الصلاة'), detail: tr('ورد ما بعد الصلاة ويتجدد عند الأذان التالي'), color: const Color(0xFFE9F2EC), iconBackgroundColor: iconBackground, iconColor: iconForeground, onTap: () => _push(context, 'أذكار وأدعية بعد الصلاة')),
        const SizedBox(height: 12),
        FeatureCard(horizontal: true, icon: Icons.edit_note, title: tr('أذكاري الخاصة'), detail: tr('أنشئ قائمتك الخاصة من الأذكار'), color: const Color(0xFFE9F2EC), iconBackgroundColor: iconBackground, iconColor: iconForeground, onTap: () => _push(context, 'أذكاري الخاصة')),
      ]);
    },
  );
  void _push(BuildContext c, String t) => openDhikrCollection(c, t);
}

class PageTitle extends StatelessWidget {
  final String title, subtitle;
  const PageTitle({super.key, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
    const SizedBox(height: 5), Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
  ]);
}


class DhikrEntry {
  final String text;
  final int target;
  final String note;
  final String? id;
  const DhikrEntry({required this.text, required this.target, this.note = 'ذِكر', this.id});

  String get category {
    if (note.contains('القرآن الكريم') || text.contains('اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ') ||
        text.startsWith('قُلْ هُوَ اللَّهُ') ||
        text.startsWith('قُلْ أَعُوذُ بِرَبِّ')) {
      return 'آيات وسور من القرآن';
    }
    if (text.contains('أصبحنا على فطرة') || text.contains('أمسينا على فطرة')) {
      return 'تجديد الإيمان';
    }
    if (text.contains('أستغفر') || text.contains('أنت ربي') || text.contains('أبوء بذنبي')) {
      return 'الاستغفار والتوبة';
    }
    if (text.contains('بسم الله الذي لا يضر') ||
        text.contains('أعوذ بكلمات الله') ||
        text.contains('حسبي الله') ||
        text.contains('عافني في بدني') ||
        text.contains('أعوذ بك من شر')) {
      return 'الحفظ والتحصين';
    }
    if (text.contains('اللهم') || text.contains('يا حي يا قيوم') ||
        text.contains('أسألك') || text.contains('أصبحنا وأصبح الملك') ||
        text.contains('أمسينا وأمسى الملك')) {
      return 'الأدعية المأثورة';
    }
    return 'التسبيح والتهليل والتحميد';
  }

  String get virtue {
    if (id == 'daily_salawat') return 'الصلاة والسلام على النبي ﷺ.';
    if (note.contains('القرآن الكريم')) {
      return 'تلاوة آيات من كتاب الله تعالى؛ يُستحب تدبّرها والعمل بما فيها.';
    }
    if (text.contains('سُبْحَانَ اللَّهِ وَبِحَمْدِهِ') ||
        text == 'سبحان الله وبحمده.') {
      return 'ورد في الحديث الصحيح أن من قال «سبحان الله وبحمده» مائة مرة في يوم حُطَّت خطاياه وإن كانت مثل زبد البحر.';
    }
    if (text.contains('اللهم أنت ربي') && text.contains('أبوء بذنبي')) {
      return 'ورد في صحيح البخاري أن من قال سيد الاستغفار موقنًا به في النهار ثم مات قبل المساء، أو في الليل ثم مات قبل الصباح، كان من أهل الجنة.';
    }
    if (text.contains('بسم الله الذي لا يضر')) {
      return 'ورد في الحديث أن من قاله ثلاث مرات صباحًا وثلاث مرات مساءً لم يضره شيء بإذن الله.';
    }
    if (text.contains('رضيت بالله ربًّا')) {
      return 'ورد في الحديث أن من قاله ثلاث مرات حين يصبح وحين يمسي كان حقًّا على الله أن يرضيه يوم القيامة.';
    }
    if (text.contains('آية الكرسي') || text.contains('اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ')) {
      return 'آية عظيمة من القرآن الكريم، وهي آية التوحيد والحفظ، ويُشرع قراءتها في أذكار الصباح والمساء.';
    }
    if (text.contains('الإخلاص') || text.startsWith('قُلْ هُوَ اللَّهُ')) {
      return 'من السور العظيمة التي يُشرع قراءتها مع المعوذتين ثلاث مرات صباحًا ومساءً.';
    }
    return 'ذكرٌ ودعاءٌ مأثور، يشتمل على تعظيم الله تعالى وسؤاله الخير والحفظ والعافية. احرص على تدبّر معناه وحضور القلب.';
  }

  String get source {
    if (note.contains('القرآن الكريم')) return note;
    if (text.contains('آية الكرسي') || text.contains('اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ')) {
      return 'القرآن الكريم: سورة البقرة، الآية 255.';
    }
    if (text.contains('سبحان الله وبحمده.') && target == 100) {
      return 'صحيح البخاري، حديث 6405؛ وصحيح مسلم، حديث 2691.';
    }
    if (text.contains('اللهم أنت ربي') && text.contains('أبوء بذنبي')) {
      return 'صحيح البخاري، كتاب الدعوات، حديث سيد الاستغفار.';
    }
    if (text.contains('بسم الله الذي لا يضر')) {
      return 'سنن أبي داود والترمذي؛ حديث عثمان بن عفان رضي الله عنه.';
    }
    if (text.contains('رضيت بالله ربًّا')) {
      return 'سنن أبي داود والترمذي.';
    }
    return note;
  }
}

const String ayatKursi = 'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ لَا تَأْخُذُهُ سِنَةٌ وَلَا نَوْمٌ لَهُ مَا فِي السَّمَاوَاتِ وَمَا فِي الْأَرْضِ مَنْ ذَا الَّذِي يَشْفَعُ عِنْدَهُ إِلَّا بِإِذْنِهِ يَعْلَمُ مَا بَيْنَ أَيْدِيهِمْ وَمَا خَلْفَهُمْ وَلَا يُحِيطُونَ بِشَيْءٍ مِنْ عِلْمِهِ إِلَّا بِمَا شَاءَ وَسِعَ كُرْسِيُّهُ السَّمَاوَاتِ وَالْأَرْضَ وَلَا يَئُودُهُ حِفْظُهُمَا وَهُوَ الْعَلِيُّ الْعَظِيمُ';
const String dhikrBasmala = 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ';
const String ikhlas = 'قُلْ هُوَ اللَّهُ أَحَدٌ، اللَّهُ الصَّمَدُ، لَمْ يَلِدْ وَلَمْ يُولَدْ، وَلَمْ يَكُنْ لَهُ كُفُوًا أَحَدٌ';
const String falaq = 'قُلْ أَعُوذُ بِرَبِّ الْفَلَقِ، مِنْ شَرِّ مَا خَلَقَ، وَمِنْ شَرِّ غَاسِقٍ إِذَا وَقَبَ، وَمِنْ شَرِّ النَّفَّاثَاتِ فِي الْعُقَدِ، وَمِنْ شَرِّ حَاسِدٍ إِذَا حَسَدَ';
const String nas = 'قُلْ أَعُوذُ بِرَبِّ النَّاسِ، مَلِكِ النَّاسِ، إِلَٰهِ النَّاسِ، مِنْ شَرِّ الْوَسْوَاسِ الْخَنَّاسِ، الَّذِي يُوَسْوِسُ فِي صُدُورِ النَّاسِ، مِنَ الْجِنَّةِ وَالنَّاسِ';

const String quranFatiha = r'''بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ۞ ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ ۞ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ ۞ مَـٰلِكِ يَوْمِ ٱلدِّينِ ۞ إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ ۞ ٱهْدِنَا ٱلصِّرَٰطَ ٱلْمُسْتَقِيمَ ۞ صِرَٰطَ ٱلَّذِينَ أَنْعَمْتَ عَلَيْهِمْ غَيْرِ ٱلْمَغْضُوبِ عَلَيْهِمْ وَلَا ٱلضَّآلِّينَ''';
const String baqarah_1_5 = r'''الٓمٓ ۞ ذَٰلِكَ ٱلْكِتَـٰبُ لَا رَيْبَ ۛ فِيهِ ۛ هُدًى لِّلْمُتَّقِينَ ۞ ٱلَّذِينَ يُؤْمِنُونَ بِٱلْغَيْبِ وَيُقِيمُونَ ٱلصَّلَوٰةَ وَمِمَّا رَزَقْنَـٰهُمْ يُنفِقُونَ ۞ وَٱلَّذِينَ يُؤْمِنُونَ بِمَآ أُنزِلَ إِلَيْكَ وَمَآ أُنزِلَ مِن قَبْلِكَ وَبِٱلْـَٔاخِرَةِ هُمْ يُوقِنُونَ ۞ أُو۟لَـٰٓئِكَ عَلَىٰ هُدًى مِّن رَّبِّهِمْ ۖ وَأُو۟لَـٰٓئِكَ هُمُ ٱلْمُفْلِحُونَ''';
const String baqarah_256_257 = r'''لَآ إِكْرَاهَ فِى ٱلدِّينِ ۖ قَد تَّبَيَّنَ ٱلرُّشْدُ مِنَ ٱلْغَىِّ ۚ فَمَن يَكْفُرْ بِٱلطَّـٰغُوتِ وَيُؤْمِنۢ بِٱللَّهِ فَقَدِ ٱسْتَمْسَكَ بِٱلْعُرْوَةِ ٱلْوُثْقَىٰ لَا ٱنفِصَامَ لَهَا ۗ وَٱللَّهُ سَمِيعٌ عَلِيمٌ ۞ ٱللَّهُ وَلِىُّ ٱلَّذِينَ ءَامَنُوا۟ يُخْرِجُهُم مِّنَ ٱلظُّلُمَـٰتِ إِلَى ٱلنُّورِ ۖ وَٱلَّذِينَ كَفَرُوٓا۟ أَوْلِيَآؤُهُمُ ٱلطَّـٰغُوتُ يُخْرِجُونَهُم مِّنَ ٱلنُّورِ إِلَى ٱلظُّلُمَـٰتِ ۗ أُو۟لَـٰٓئِكَ أَصْحَـٰبُ ٱلنَّارِ ۖ هُمْ فِيهَا خَـٰلِدُونَ''';
const String baqarah_284_286 = r'''لِّلَّهِ مَا فِى ٱلسَّمَـٰوَٰتِ وَمَا فِى ٱلْأَرْضِ ۗ وَإِن تُبْدُوا۟ مَا فِىٓ أَنفُسِكُمْ أَوْ تُخْفُوهُ يُحَاسِبْكُم بِهِ ٱللَّهُ ۖ فَيَغْفِرُ لِمَن يَشَآءُ وَيُعَذِّبُ مَن يَشَآءُ ۗ وَٱللَّهُ عَلَىٰ كُلِّ شَىْءٍ قَدِيرٌ ۞ ءَامَنَ ٱلرَّسُولُ بِمَآ أُنزِلَ إِلَيْهِ مِن رَّبِّهِۦ وَٱلْمُؤْمِنُونَ ۚ كُلٌّ ءَامَنَ بِٱللَّهِ وَمَلَـٰٓئِكَتِهِۦ وَكُتُبِهِۦ وَرُسُلِهِۦ لَا نُفَرِّقُ بَيْنَ أَحَدٍ مِّن رُّسُلِهِۦ ۚ وَقَالُوا۟ سَمِعْنَا وَأَطَعْنَا ۖ غُفْرَانَكَ رَبَّنَا وَإِلَيْكَ ٱلْمَصِيرُ ۞ لَا يُكَلِّفُ ٱللَّهُ نَفْسًا إِلَّا وُسْعَهَا ۚ لَهَا مَا كَسَبَتْ وَعَلَيْهَا مَا ٱكْتَسَبَتْ ۗ رَبَّنَا لَا تُؤَاخِذْنَآ إِن نَّسِينَآ أَوْ أَخْطَأْنَا ۚ رَبَّنَا وَلَا تَحْمِلْ عَلَيْنَآ إِصْرًا كَمَا حَمَلْتَهُۥ عَلَى ٱلَّذِينَ مِن قَبْلِنَا ۚ رَبَّنَا وَلَا تُحَمِّلْنَا مَا لَا طَاقَةَ لَنَا بِهِۦ ۖ وَٱعْفُ عَنَّا وَٱغْفِرْ لَنَا وَٱرْحَمْنَآ ۚ أَنتَ مَوْلَىٰنَا فَٱنصُرْنَا عَلَى ٱلْقَوْمِ ٱلْكَـٰفِرِينَ''';
const String aliImran_1_2 = r'''الٓمٓ ۞ ٱللَّهُ لَآ إِلَـٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ''';
const String isra_110_111 = r'''قُلِ ٱدْعُوا۟ ٱللَّهَ أَوِ ٱدْعُوا۟ ٱلرَّحْمَـٰنَ ۖ أَيًّا مَّا تَدْعُوا۟ فَلَهُ ٱلْأَسْمَآءُ ٱلْحُسْنَىٰ ۚ وَلَا تَجْهَرْ بِصَلَاتِكَ وَلَا تُخَافِتْ بِهَا وَٱبْتَغِ بَيْنَ ذَٰلِكَ سَبِيلًا ۞ وَقُلِ ٱلْحَمْدُ لِلَّهِ ٱلَّذِى لَمْ يَتَّخِذْ وَلَدًا وَلَمْ يَكُن لَّهُۥ شَرِيكٌ فِى ٱلْمُلْكِ وَلَمْ يَكُن لَّهُۥ وَلِىٌّ مِّنَ ٱلذُّلِّ ۖ وَكَبِّرْهُ تَكْبِيرًۢا''';
const String taha_111_112 = r'''وَعَنَتِ ٱلْوُجُوهُ لِلْحَىِّ ٱلْقَيُّومِ ۖ وَقَدْ خَابَ مَنْ حَمَلَ ظُلْمًا ۞ وَمَن يَعْمَلْ مِنَ ٱلصَّـٰلِحَـٰتِ وَهُوَ مُؤْمِنٌ فَلَا يَخَافُ ظُلْمًا وَلَا هَضْمًا''';
const String muminun_115_118 = r'''أَفَحَسِبْتُمْ أَنَّمَا خَلَقْنَـٰكُمْ عَبَثًا وَأَنَّكُمْ إِلَيْنَا لَا تُرْجَعُونَ ۞ فَتَعَـٰلَى ٱللَّهُ ٱلْمَلِكُ ٱلْحَقُّ ۖ لَآ إِلَـٰهَ إِلَّا هُوَ رَبُّ ٱلْعَرْشِ ٱلْكَرِيمِ ۞ وَمَن يَدْعُ مَعَ ٱللَّهِ إِلَـٰهًا ءَاخَرَ لَا بُرْهَـٰنَ لَهُۥ بِهِۦ فَإِنَّمَا حِسَابُهُۥ عِندَ رَبِّهِۦٓ ۚ إِنَّهُۥ لَا يُفْلِحُ ٱلْكَـٰفِرُونَ ۞ وَقُل رَّبِّ ٱغْفِرْ وَٱرْحَمْ وَأَنتَ خَيْرُ ٱلرَّٰحِمِينَ''';
const String rum_17_26 = r'''فَسُبْحَـٰنَ ٱللَّهِ حِينَ تُمْسُونَ وَحِينَ تُصْبِحُونَ ۞ وَلَهُ ٱلْحَمْدُ فِى ٱلسَّمَـٰوَٰتِ وَٱلْأَرْضِ وَعَشِيًّا وَحِينَ تُظْهِرُونَ ۞ يُخْرِجُ ٱلْحَىَّ مِنَ ٱلْمَيِّتِ وَيُخْرِجُ ٱلْمَيِّتَ مِنَ ٱلْحَىِّ وَيُحْىِ ٱلْأَرْضَ بَعْدَ مَوْتِهَا ۚ وَكَذَٰلِكَ تُخْرَجُونَ ۞ وَمِنْ ءَايَـٰتِهِۦٓ أَنْ خَلَقَكُم مِّن تُرَابٍ ثُمَّ إِذَآ أَنتُم بَشَرٌ تَنتَشِرُونَ ۞ وَمِنْ ءَايَـٰتِهِۦٓ أَنْ خَلَقَ لَكُم مِّنْ أَنفُسِكُمْ أَزْوَٰجًا لِّتَسْكُنُوٓا۟ إِلَيْهَا وَجَعَلَ بَيْنَكُم مَّوَدَّةً وَرَحْمَةً ۚ إِنَّ فِى ذَٰلِكَ لَـَٔايَـٰتٍ لِّقَوْمٍ يَتَفَكَّرُونَ ۞ وَمِنْ ءَايَـٰتِهِۦ خَلْقُ ٱلسَّمَـٰوَٰتِ وَٱلْأَرْضِ وَٱخْتِلَـٰفُ أَلْسِنَتِكُمْ وَأَلْوَٰنِكُمْ ۚ إِنَّ فِى ذَٰلِكَ لَـَٔايَـٰتٍ لِّلْعَـٰلِمِينَ ۞ وَمِنْ ءَايَـٰتِهِۦ مَنَامُكُم بِٱلَّيْلِ وَٱلنَّهَارِ وَٱبْتِغَآؤُكُم مِّن فَضْلِهِۦٓ ۚ إِنَّ فِى ذَٰلِكَ لَـَٔايَـٰتٍ لِّقَوْمٍ يَسْمَعُونَ ۞ وَمِنْ ءَايَـٰتِهِۦ يُرِيكُمُ ٱلْبَرْقَ خَوْفًا وَطَمَعًا وَيُنَزِّلُ مِنَ ٱلسَّمَآءِ مَآءً فَيُحْىِۦ بِهِ ٱلْأَرْضَ بَعْدَ مَوْتِهَآ ۚ إِنَّ فِى ذَٰلِكَ لَـَٔايَـٰتٍ لِّقَوْمٍ يَعْقِلُونَ ۞ وَمِنْ ءَايَـٰتِهِۦٓ أَن تَقُومَ ٱلسَّمَـٰٓءُ وَٱلْأَرْضُ بِأَمْرِهِۦ ۚ ثُمَّ إِذَا دَعَاكُمْ دَعْوَةً مِّنَ ٱلْأَرْضِ إِذَآ أَنتُمْ تَخْرُجُونَ ۞ وَلَهُۥ مَن فِى ٱلسَّمَـٰوَٰتِ وَٱلْأَرْضِ ۖ كُلٌّ لَّهُۥ قَـٰنِتُونَ''';
const String ghafir_1_3 = r'''حمٓ ۞ تَنزِيلُ ٱلْكِتَـٰبِ مِنَ ٱللَّهِ ٱلْعَزِيزِ ٱلْعَلِيمِ ۞ غَافِرِ ٱلذَّنۢبِ وَقَابِلِ ٱلتَّوْبِ شَدِيدِ ٱلْعِقَابِ ذِى ٱلطَّوْلِ ۖ لَآ إِلَـٰهَ إِلَّا هُوَ ۖ إِلَيْهِ ٱلْمَصِيرُ''';
const String hashr_22_24 = r'''هُوَ ٱللَّهُ ٱلَّذِى لَآ إِلَـٰهَ إِلَّا هُوَ ۖ عَـٰلِمُ ٱلْغَيْبِ وَٱلشَّهَـٰدَةِ ۖ هُوَ ٱلرَّحْمَـٰنُ ٱلرَّحِيمُ ۞ هُوَ ٱللَّهُ ٱلَّذِى لَآ إِلَـٰهَ إِلَّا هُوَ ٱلْمَلِكُ ٱلْقُدُّوسُ ٱلسَّلَـٰمُ ٱلْمُؤْمِنُ ٱلْمُهَيْمِنُ ٱلْعَزِيزُ ٱلْجَبَّارُ ٱلْمُتَكَبِّرُ ۚ سُبْحَـٰنَ ٱللَّهِ عَمَّا يُشْرِكُونَ ۞ هُوَ ٱللَّهُ ٱلْخَـٰلِقُ ٱلْبَارِئُ ٱلْمُصَوِّرُ ۖ لَهُ ٱلْأَسْمَآءُ ٱلْحُسْنَىٰ ۚ يُسَبِّحُ لَهُۥ مَا فِى ٱلسَّمَـٰوَٰتِ وَٱلْأَرْضِ ۖ وَهُوَ ٱلْعَزِيزُ ٱلْحَكِيمُ''';
const String zalzalah_1_8 = r'''إِذَا زُلْزِلَتِ ٱلْأَرْضُ زِلْزَالَهَا ۞ وَأَخْرَجَتِ ٱلْأَرْضُ أَثْقَالَهَا ۞ وَقَالَ ٱلْإِنسَـٰنُ مَا لَهَا ۞ يَوْمَئِذٍ تُحَدِّثُ أَخْبَارَهَا ۞ بِأَنَّ رَبَّكَ أَوْحَىٰ لَهَا ۞ يَوْمَئِذٍ يَصْدُرُ ٱلنَّاسُ أَشْتَاتًا لِّيُرَوْا۟ أَعْمَـٰلَهُمْ ۞ فَمَن يَعْمَلْ مِثْقَالَ ذَرَّةٍ خَيْرًا يَرَهُۥ ۞ وَمَن يَعْمَلْ مِثْقَالَ ذَرَّةٍ شَرًّا يَرَهُۥ''';
const String kafirun_1_6 = r'''قُلْ يَـٰٓأَيُّهَا ٱلْكَـٰفِرُونَ ۞ لَآ أَعْبُدُ مَا تَعْبُدُونَ ۞ وَلَآ أَنتُمْ عَـٰبِدُونَ مَآ أَعْبُدُ ۞ وَلَآ أَنَا۠ عَابِدٌ مَّا عَبَدتُّمْ ۞ وَلَآ أَنتُمْ عَـٰبِدُونَ مَآ أَعْبُدُ ۞ لَكُمْ دِينُكُمْ وَلِىَ دِينِ''';
const String nasr_1_3 = r'''إِذَا جَآءَ نَصْرُ ٱللَّهِ وَٱلْفَتْحُ ۞ وَرَأَيْتَ ٱلنَّاسَ يَدْخُلُونَ فِى دِينِ ٱللَّهِ أَفْوَاجًا ۞ فَسَبِّحْ بِحَمْدِ رَبِّكَ وَٱسْتَغْفِرْهُ ۚ إِنَّهُۥ كَانَ تَوَّابًۢا''';


const _dailySalawatIndex = 2;

int _dhikrStorageIndex(String title, int index) {
  if (title != 'أذكار الصباح' && title != 'أذكار المساء') return index;
  // Keep existing daily counters tied to their original entries.
  if (index == _dailySalawatIndex) return -1;
  return index > _dailySalawatIndex ? index - 1 : index;
}

const _dailySalawat = DhikrEntry(
  text: 'اللَّهُمَّ صَلِّ عَلَى سَيِّدِنَا مُحَمَّدٍ',
  target: 10,
  note: 'الصلاة على النبي ﷺ',
  id: 'daily_salawat',
);

List<DhikrEntry> adhkarFor(String title) {
  if (title == 'أذكار وأدعية بعد الصلاة') {
    return const [
      DhikrEntry(text: 'أَسْتَغْفِرُ اللهَ', target: 3, note: 'ثلاث مرات · صحيح مسلم'),
      DhikrEntry(text: 'اللَّهُمَّ أَنْتَ السَّلَامُ، وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ', target: 1, note: 'صحيح مسلم'),
      DhikrEntry(text: 'لَا إِلَهَ إِلَّا اللهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، اللَّهُمَّ لَا مَانِعَ لِمَا أَعْطَيْتَ، وَلَا مُعْطِيَ لِمَا مَنَعْتَ، وَلَا يَنْفَعُ ذَا الْجَدِّ مِنْكَ الْجَدُّ', target: 1, note: 'متفق عليه'),
      DhikrEntry(text: 'سُبْحَانَ اللهِ', target: 33, note: 'ثلاث وثلاثون مرة · صحيح مسلم'),
      DhikrEntry(text: 'الْحَمْدُ لِلَّهِ', target: 33, note: 'ثلاث وثلاثون مرة · صحيح مسلم'),
      DhikrEntry(text: 'اللهُ أَكْبَرُ', target: 33, note: 'ثلاث وثلاثون مرة · صحيح مسلم'),
      DhikrEntry(text: 'لَا إِلَهَ إِلَّا اللهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ', target: 1, note: 'تمام المائة · صحيح مسلم'),
      DhikrEntry(text: ayatKursi, target: 1, note: 'آية الكرسي · سورة البقرة: 255 · ورد في الحديث قراءتها دبر كل صلاة'),
      DhikrEntry(text: 'اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ، وَشُكْرِكَ، وَحُسْنِ عِبَادَتِكَ', target: 1, note: 'رواه أبو داود والنسائي'),
      DhikrEntry(text: '$dhikrBasmala\n$ikhlas', target: 1, note: 'سورة الإخلاص · قراءة المعوذات دبر كل صلاة · رواه أبو داود والنسائي'),
      DhikrEntry(text: '$dhikrBasmala\n$falaq', target: 1, note: 'سورة الفلق · قراءة المعوذات دبر كل صلاة · رواه أبو داود والنسائي'),
      DhikrEntry(text: '$dhikrBasmala\n$nas', target: 1, note: 'سورة الناس · قراءة المعوذات دبر كل صلاة · رواه أبو داود والنسائي'),
    ];
  }

  if (title == 'أذكار الصباح') {
    return [
      DhikrEntry(text: ayatKursi, target: 1, note: 'آية الكرسي · سورة البقرة: 255 · رواه الحاكم وابن حبان'),
      const DhikrEntry(text: 'أصبحنا على فطرة الإسلام وكلمة الإخلاص، ودين نبينا محمد صلى الله عليه وسلم، ومِلَّةِ أبينا إبراهيم، حنيفاً مسلماً، وما كان من المشركين.', target: 1, note: 'رواه أحمد'),
      _dailySalawat,
      const DhikrEntry(text: 'رضيت بالله رباً، وبالإسلام ديناً، وبمحمد صلى الله عليه وسلم نبياً.', target: 3, note: 'ثلاث مرات · رواه أصحاب السنن'),
      const DhikrEntry(text: 'اللهم إني أسألك علماً نافعاً، ورزقاً طيباً، وعملاً متقبلاً.', target: 1, note: 'رواه ابن ماجه'),
      const DhikrEntry(text: 'اللهم بك أصبحنا، وبك أمسينا، وبك نحيا، وبك نموت، وإليك النشور.', target: 1, note: 'رواه أصحاب السنن عدا النسائي'),
      const DhikrEntry(text: 'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير.', target: 1, note: 'رواه البزار والطبراني في الدعاء'),
      const DhikrEntry(text: 'يا حيُّ يا قيوم برحمتك أستغيثُ، أصلح لي شأني كله، ولا تَكلني إلى نفسي طَرْفَةَ عين أبداً.', target: 1, note: 'رواه البزار'),
      const DhikrEntry(text: 'اللهم أنت ربي، لا إله إلا أنت، خلقتني وأنا عبدُك، وأنا على عهدِك ووعدِك ما استطعتُ، أعوذ بك من شر ما صنعتُ، أبوءُ لَكَ بنعمتكَ عَلَيَّ، وأبوء بذنبي، فاغفر لي، فإنه لا يغفرُ الذنوب إلا أنت.', target: 1, note: 'سيد الاستغفار · رواه البخاري'),
      const DhikrEntry(text: 'اللهم فاطر السموات والأرض، عالم الغيب والشهادة، رب كل شيء ومليكه، أشهد أن لا إله إلا أنت، أعوذ بك من شرّ نفسي، ومن شرّ الشيطان وشركه، وأن أقترف على نفسي سوءاً، أو أجره إلى مسلم.', target: 1, note: 'رواه الترمذي'),
      const DhikrEntry(text: 'أصبحنا وأصبح الملك لله، والحمد لله ولا إله إلا الله وحده لا شريك له، له الملك وله الحمد، وهو على كل شيء قدير، أسألك خير ما في هذا اليوم، وخير ما بعده، وأعوذ بك من شر هذا اليوم، وشر ما بعده، وأعوذ بك من الكسل وسوء الكبر، وأعوذ بك من عذاب النار وعذاب القبر.', target: 1, note: 'رواه مسلم'),
      const DhikrEntry(text: 'اللهم إني أسألك العفو والعافية في الدنيا والآخرة، اللهم أسألك العفو والعافية في ديني ودنياي وأهلي ومالي، اللهم استر عوراتي، وآمن روعاتي، واحفظني من بين يدي، ومن خلفي، وعن يميني، وعن شمالي، ومن فوقي، وأعوذ بك أن أغتال من تحتي.', target: 1, note: 'رواه أبو داود وابن ماجه'),
      const DhikrEntry(text: 'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء، وهو السميع العليم.', target: 3, note: 'ثلاث مرات · رواه أصحاب السنن عدا النسائي'),
      const DhikrEntry(text: 'سبحان الله عدد خلقه، سبحان الله رضا نفسه، سبحان الله زنة عرشه، سبحان الله مداد كلماته.', target: 3, note: 'ثلاث مرات · رواه مسلم'),
      const DhikrEntry(text: 'اللهم عافني في بدني، اللهم عافني في سمعي، اللهم عافني في بصري، لا إله إلا أنت، اللهم إني أعوذ بك من الكفر والفقر، اللهم إني أعوذ بك من عذاب القبر، لا إله إلا أنت.', target: 3, note: 'ثلاث مرات · رواه أبو داود'),
      DhikrEntry(text: '$dhikrBasmala\n$ikhlas', target: 3, note: 'سورة الإخلاص · ثلاث مرات'),
      DhikrEntry(text: '$dhikrBasmala\n$falaq', target: 3, note: 'سورة الفلق · ثلاث مرات'),
      DhikrEntry(text: '$dhikrBasmala\n$nas', target: 3, note: 'سورة الناس · ثلاث مرات'),
      const DhikrEntry(text: 'حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم.', target: 7, note: 'سبع مرات · رواه أبو داود'),
      const DhikrEntry(text: 'اللهم إني أصبحت، أُشهدك وأُشهد حملة عرشك وملائكتك وجميع خلقك أنك أنت الله، وحدك لا شريك لك وأن محمداً عبدك ورسولك.', target: 4, note: 'أربع مرات · أبو داود والترمذي'),
      const DhikrEntry(text: 'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، يحيي ويميت، وهو على كل شيء قدير.', target: 10, note: 'عشر مرات · رواه ابن حبان'),
      const DhikrEntry(text: 'سبحان الله وبحمده. أو: سبحان الله العظيم وبحمده.', target: 100, note: 'مائة مرة أو أكثر · رواه مسلم'),
      const DhikrEntry(text: 'أستغفر الله.', target: 100, note: 'مائة مرة · رواه ابن أبي شيبة'),
      const DhikrEntry(text: 'سبحان الله، والحمد لله، والله أكبر، لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير.', target: 100, note: 'مائة مرة أو أكثر · رواه الترمذي'),
    ];
  }

  if (title == 'أذكار المساء') {
    return [
      DhikrEntry(text: ayatKursi, target: 1, note: 'آية الكرسي · سورة البقرة: 255 · رواه الحاكم وابن حبان'),
      const DhikrEntry(text: 'أمسينا على فطرة الإسلام وكلمة الإخلاص، ودين نبينا محمد صلى الله عليه وسلم، ومِلَّةِ أبينا إبراهيم، حنيفاً مسلماً، وما كان من المشركين.', target: 1, note: 'رواه أحمد'),
      _dailySalawat,
      const DhikrEntry(text: 'رضيت بالله رباً، وبالإسلام ديناً، وبمحمد صلى الله عليه وسلم نبياً.', target: 3, note: 'ثلاث مرات · رواه أصحاب السنن'),
      const DhikrEntry(text: 'اللهم بك أمسينا، وبك أصبحنا، وبك نحيا، وبك نموت، وإليك المصير.', target: 1, note: 'رواه أصحاب السنن عدا النسائي'),
      const DhikrEntry(text: 'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير.', target: 1, note: 'رواه البزار والطبراني في الدعاء'),
      const DhikrEntry(text: 'يا حيُّ يا قيوم برحمتك أستغيثُ، أصلح لي شأني كله، ولا تَكلني إلى نفسي طَرْفَةَ عين أبداً.', target: 1, note: 'رواه البزار'),
      const DhikrEntry(text: 'اللهم أنت ربي، لا إله إلا أنت، خلقتني وأنا عبدُك، وأنا على عهدِك ووعدِك ما استطعتُ، أعوذ بك من شر ما صنعتُ، أبوءُ لَكَ بنعمتكَ عَلَيَّ، وأبوء بذنبي، فاغفر لي، فإنه لا يغفرُ الذنوب إلا أنت.', target: 1, note: 'سيد الاستغفار · رواه البخاري'),
      const DhikrEntry(text: 'اللهم فاطر السموات والأرض، عالم الغيب والشهادة، رب كل شيء ومليكه، أشهد أن لا إله إلا أنت، أعوذ بك من شرّ نفسي، ومن شرّ الشيطان وشركه، وأن أقترف على نفسي سوءاً، أو أجره إلى مسلم.', target: 1, note: 'رواه الترمذي'),
      const DhikrEntry(text: 'أمسينا وأمسى الملك لله، والحمد لله، لا إله إلا الله وحده لا شريك له، اللهم إني أسألك من خير ما في هذه الليلة، وخير ما بعدها، اللهم إني أعوذ بك من شر هذه الليلة وشر ما بعدها، اللهم إني أعوذ بك من الكسل وسوء الكبر، وأعوذ بك من عذاب في النار وعذاب في القبر.', target: 1, note: 'رواه مسلم'),
      const DhikrEntry(text: 'اللهم إني أسألك العفو والعافية في الدنيا والآخرة، اللهم أسألك العفو والعافية في ديني ودنياي وأهلي ومالي، اللهم استر عوراتي، وآمن روعاتي، واحفظني من بين يدي، ومن خلفي، وعن يميني، وعن شمالي، ومن فوقي، وأعوذ بك أن أغتال من تحتي.', target: 1, note: 'رواه أبو داود وابن ماجه'),
      const DhikrEntry(text: 'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء، وهو السميع العليم.', target: 3, note: 'ثلاث مرات · رواه أصحاب السنن عدا النسائي'),
      const DhikrEntry(text: 'أعوذ بكلمات الله التامَّات من شر ما خلق.', target: 3, note: 'ثلاث مرات · رواه مسلم'),
      const DhikrEntry(text: 'اللهم عافني في بدني، اللهم عافني في سمعي، اللهم عافني في بصري، لا إله إلا أنت، اللهم إني أعوذ بك من الكفر والفقر، اللهم إني أعوذ بك من عذاب القبر، لا إله إلا أنت.', target: 3, note: 'ثلاث مرات · رواه أبو داود'),
      DhikrEntry(text: '$dhikrBasmala\n$ikhlas', target: 3, note: 'سورة الإخلاص · ثلاث مرات'),
      DhikrEntry(text: '$dhikrBasmala\n$falaq', target: 3, note: 'سورة الفلق · ثلاث مرات'),
      DhikrEntry(text: '$dhikrBasmala\n$nas', target: 3, note: 'سورة الناس · ثلاث مرات'),
      const DhikrEntry(text: 'حسبي الله لا إله إلا هو عليه توكلت وهو رب العرش العظيم.', target: 7, note: 'سبع مرات · رواه أبو داود'),
      const DhikrEntry(text: 'اللهم إني أمسيت أُشهدك، وأُشهد حملة عرشك، وملائكتك وجميع خلقك، أنك أنت الله، وحدك لا شريك لك، وأن محمداً عبدك ورسولك.', target: 4, note: 'أربع مرات · رواه أبو داود والترمذي'),
      const DhikrEntry(text: 'لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، يحيي ويميت، وهو على كل شيء قدير.', target: 10, note: 'عشر مرات · رواه ابن حبان'),
      const DhikrEntry(text: 'سبحان الله وبحمده. أو: سبحان الله العظيم وبحمده.', target: 100, note: 'مائة مرة أو أكثر · رواه مسلم'),
      const DhikrEntry(text: 'أستغفر الله.', target: 100, note: 'مائة مرة · رواه ابن أبي شيبة'),
      const DhikrEntry(text: 'سبحان الله، والحمد لله، والله أكبر، لا إله إلا الله وحده، لا شريك له، له الملك، وله الحمد، وهو على كل شيء قدير.', target: 100, note: 'مائة مرة أو أكثر · رواه الترمذي'),
    ];
  }

  if (title == 'أذكار من السنة') {
    return [
      const DhikrEntry(text: 'أَعُوذُ بِاللهِ السَّمِيعِ الْعَلِيمِ مِنَ الشَّيْطَانِ الرَّجِيمِ', target: 1, note: 'استعاذة قبل التلاوة'),
      DhikrEntry(text: quranFatiha, target: 1, note: 'القرآن الكريم · سورة الفاتحة'),
      DhikrEntry(text: '$dhikrBasmala\n$baqarah_1_5', target: 1, note: 'القرآن الكريم · سورة البقرة: 1-5'),
      DhikrEntry(text: '$ayatKursi\n$baqarah_256_257', target: 1, note: 'القرآن الكريم · سورة البقرة: 255-257'),
      DhikrEntry(text: baqarah_284_286, target: 1, note: 'القرآن الكريم · سورة البقرة: 284-286'),
      DhikrEntry(text: '$dhikrBasmala\n$aliImran_1_2', target: 1, note: 'القرآن الكريم · سورة آل عمران: 1-2'),
      const DhikrEntry(text: 'حَسْبِيَ اللهُ لا إِلَهَ إِلاَّ هُوَ عَلَيْهِ تَوَكَّلْتُ وَهُوَ رَبُّ الْعَرْشِ الْعَظِيمِ', target: 7, note: 'التوبة: 129 · سبع مرات'),
      DhikrEntry(text: '$dhikrBasmala\n$isra_110_111', target: 1, note: 'القرآن الكريم · سورة الإسراء: 110-111'),
      DhikrEntry(text: taha_111_112, target: 1, note: 'القرآن الكريم · سورة طه: 111-112'),
      DhikrEntry(text: muminun_115_118, target: 1, note: 'القرآن الكريم · سورة المؤمنون: 115-118'),
      DhikrEntry(text: rum_17_26, target: 1, note: 'القرآن الكريم · سورة الروم: 17-26'),
      DhikrEntry(text: '$dhikrBasmala\n$ghafir_1_3', target: 1, note: 'القرآن الكريم · سورة غافر: 1-3'),
      DhikrEntry(text: hashr_22_24, target: 1, note: 'القرآن الكريم · سورة الحشر: 22-24'),
      DhikrEntry(text: '$dhikrBasmala\n$zalzalah_1_8', target: 1, note: 'القرآن الكريم · سورة الزلزلة: 1-8'),
      DhikrEntry(text: '$dhikrBasmala\n$kafirun_1_6', target: 1, note: 'القرآن الكريم · سورة الكافرون: 1-6'),
      DhikrEntry(text: '$dhikrBasmala\n$nasr_1_3', target: 1, note: 'القرآن الكريم · سورة النصر: 1-3'),
      DhikrEntry(text: '$dhikrBasmala\n$ikhlas', target: 3, note: 'سورة الإخلاص · ثلاث مرات'),
      DhikrEntry(text: '$dhikrBasmala\n$falaq', target: 3, note: 'سورة الفلق · ثلاث مرات'),
      DhikrEntry(text: '$dhikrBasmala\n$nas', target: 3, note: 'سورة الناس · ثلاث مرات'),
      const DhikrEntry(text: 'أصبحنا وأصبح الملك لله، والحمد لله لا شريك له، لا إله إلا هو وإليه النشور.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'أصبحنا على فطرة الإسلام، وكلمة الإخلاص، وعلى دين نبينا محمد صلى الله عليه وسلم، وعلى ملة أبينا إبراهيم حنيفاً وما كان من المشركين.', target: 3, note: 'ثلاث مرات · رواه أحمد'),
      const DhikrEntry(text: 'اللهم إني أصبحت منك في نعمة وعافية وستر، فأتم علي نعمتك وعافيتك وسترك في الدنيا والآخرة.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم ما أصبح بي من نعمة أو بأحد من خلقك فمنك وحدك لا شريك لك فلك الحمد ولك الشكر.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'يا ربي لك الحمد كما ينبغي لجلال وجهك وعظيم سلطانك.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'رضيت بالله رباً، وبالإسلام ديناً، وبمحمد نبياً ورسولاً.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'سبحان الله وبحمده عدد خلقه ورضا نفسه وزنة عرشه ومداد كلماته.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'بسم الله الذي لا يضر مع اسمه شيء في الأرض ولا في السماء وهو السميع العليم.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم إنا نعوذ بك من أن نشرك بك شيئاً نعلمه ونستغفرك لما لا نعلمه.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'أعوذ بكلمات الله التامات من شر ما خلق.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم إني أعوذ بك من الهم والحزن، وأعوذ بك من العجز والكسل، وأعوذ بك من الجبن والبخل، وأعوذ بك من غلبة الدين وقهر الرجال.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم عافني في بدني، اللهم عافني في سمعي، اللهم عافني في بصري.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم إني أعوذ بك من الكفر والفقر، وأعوذ بك من عذاب القبر، لا إله إلا أنت.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم أنت ربي، لا إله إلا أنت، خلقتني وأنا عبدك، وأنا على عهدك ووعدك ما استطعت، أعوذ بك من شر ما صنعت، أبوء لك بنعمتك علي، وأبوء بذنبي، فاغفر لي فإنه لا يغفر الذنوب إلا أنت.', target: 3, note: 'ثلاث مرات · سيد الاستغفار'),
      const DhikrEntry(text: 'أستغفر الله العظيم الذي لا إله إلا هو الحي القيوم وأتوب إليه.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم صل على سيدنا محمد وعلى آل سيدنا محمد، كما صليت على سيدنا إبراهيم وعلى آل سيدنا إبراهيم، وبارك على سيدنا محمد وعلى آل سيدنا محمد، كما باركت على سيدنا إبراهيم وعلى آل سيدنا إبراهيم في العالمين، إنك حميد مجيد.', target: 10, note: 'عشر مرات'),
      const DhikrEntry(text: 'سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر.', target: 100, note: 'مائة مرة'),
      const DhikrEntry(text: 'لا إله إلا الله وحده لا شريك له، له الملك وله الحمد، وهو على كل شيء قدير.', target: 10, note: 'عشر مرات'),
      const DhikrEntry(text: 'سبحانك اللهم وبحمدك، أشهد أن لا إله إلا أنت، أستغفرك وأتوب إليك.', target: 3, note: 'ثلاث مرات'),
      const DhikrEntry(text: 'اللهم صل على سيدنا محمد عبدك ورسولك النبي الأمي وعلى آله وصحبه وسلم تسليماً عدد ما أحاط به علمك وخط به قلمك وأحصاه كتابك، وارض اللهم عن ساداتنا أبي بكر وعمر وعثمان وعلي، وعن الصحابة أجمعين وعن التابعين وتابعيهم بإحسان إلى يوم الدين.', target: 1, note: 'صيغة صلاة وسلام وترضٍّ'),
      const DhikrEntry(text: 'سُبْحَانَ رَبِّكَ رَبِّ الْعِزَّةِ عَمَّا يَصِفُونَ، وَسَلَامٌ عَلَى الْمُرْسَلِينَ، وَالْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ.', target: 1, note: 'القرآن الكريم · الصافات: 180-182'),
      const DhikrEntry(text: 'اللهم آتنا في الدنيا حسنة وفي الآخرة حسنة وقنا عذاب النار.', target: 1, note: 'القرآن الكريم · البقرة: 201'),
    ];
  }

  return const [
    DhikrEntry(text: 'سبحان الله وبحمده، سبحان الله العظيم.', target: 100, note: 'متفق عليه'),
    DhikrEntry(text: 'لا حول ولا قوة إلا بالله.', target: 100, note: 'كنز من كنوز الجنة · متفق عليه'),
    DhikrEntry(text: 'كلمتان خفيفتان على اللسان، ثقيلتان في الميزان، حبيبتان إلى الرحمن: سبحان الله وبحمده، سبحان الله العظيم.', target: 1, note: 'متفق عليه'),
    DhikrEntry(text: 'من قال: سبحان الله وبحمده مائة مرة، حُطَّت خطاياه وإن كانت مثل زبد البحر.', target: 100, note: 'رواه البخاري ومسلم'),
    DhikrEntry(text: 'اللهم صل وسلم على نبينا محمد.', target: 10, note: 'الصلاة على النبي ﷺ'),
    DhikrEntry(text: 'أستغفر الله وأتوب إليه.', target: 100, note: 'رواه البخاري'),
  ];
}
