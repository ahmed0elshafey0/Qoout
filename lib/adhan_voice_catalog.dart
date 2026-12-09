/// Canonical voice IDs for MP3 files in the project-root `azan/` folder.
class AdhanVoiceOption {
  final String key;
  final String ar;
  final String en;

  const AdhanVoiceOption({required this.key, required this.ar, required this.en});
}

class AdhanVoiceCatalog {
  AdhanVoiceCatalog._();

  static List<AdhanVoiceOption> custom = [];
  static List<AdhanVoiceOption> get voices => [...builtInVoices, ...custom];
  static const builtInVoices = <AdhanVoiceOption>[
    AdhanVoiceOption(key: 'mahmoud_mohamed_ramadan', ar: 'محمود محمد رمضان', en: 'Mahmoud Mohamed Ramadan'),
    AdhanVoiceOption(key:'nasr_el_din_tobar', ar:'نصر الدين طوبار', en:'Nasr El-Din Tobar'),
    AdhanVoiceOption(key: 'quds_nour_al_din_hamza', ar: 'القدس - نور الدين حمزة', en: 'Quds - Nour al-Din Hamza'),
    AdhanVoiceOption(key: 'makkah_ali_ahmed_molla', ar: 'مكة - علي أحمد ملا', en: 'Makkah - Ali Ahmed Molla'),
    AdhanVoiceOption(key: 'quds_nagy_qazaz', ar: 'القدس - ناجي قزاز', en: 'Quds - Nagy Qazaz'),
    AdhanVoiceOption(key: 'cairo_ahmed_hadad', ar: 'القاهرة - أحمد حداد', en: 'Cairo - Ahmed Hadad'),
    AdhanVoiceOption(key: 'cairo_abdelbaset_abd_elsamad', ar: 'القاهرة - عبد الباسط عبد الصمد', en: 'Cairo - Abdelbaset Abd Elsamed'),
    AdhanVoiceOption(key: 'cairo_mohamed_refaat', ar: 'القاهرة - محمد رفعت', en: 'Cairo - Mohamed Refaat'),
    AdhanVoiceOption(key: 'madinah_essam_bukhari', ar: 'المدينة - عصام بخاري', en: 'Madinah - Essam Bukhari'),
    AdhanVoiceOption(key: 'cairo_mahmoud_kalil_elhosary', ar: 'القاهرة - محمود خليل الحصري', en: 'Cairo - Mahmoud Kalil Elhosary'),
    AdhanVoiceOption(key: 'cairo_mohamed_ali_elbana', ar: 'القاهرة - محمود علي البنا', en: 'Cairo - Mahmoud Ali Elbana'),
  ];

  static const defaultVoice = 'quds_nagy_qazaz';
  static const systemNotification = 'system_notification';
  static const Set<String> _supported = {
    'mahmoud_mohamed_ramadan', 'nasr_el_din_tobar', 'quds_nour_al_din_hamza', 'makkah_ali_ahmed_molla', 'quds_nagy_qazaz',
    'cairo_ahmed_hadad', 'cairo_abdelbaset_abd_elsamad', 'cairo_mohamed_refaat',
    'madinah_essam_bukhari', 'cairo_mahmoud_kalil_elhosary', 'cairo_mohamed_ali_elbana',
  };

  static String defaultForPrayer(String prayerKey) => defaultVoice;

  static String resolveForPrayer(String prayerKey, String? storedValue) {
    if (RegExp(r'^custom_[a-f0-9]{32}$').hasMatch(storedValue ?? '')) return storedValue!;
    final normalized = (storedValue ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    const legacyAliases = <String, String>{
      'abdelbaset_abdelsamad': 'cairo_abdelbaset_abd_elsamad',
      'makkah_azan': 'makkah_ali_ahmed_molla',
      'quds_azan': 'quds_nagy_qazaz',
    };
    final migrated = legacyAliases[normalized] ?? normalized;
    return _supported.contains(migrated) ? migrated : defaultVoice;
  }
}
