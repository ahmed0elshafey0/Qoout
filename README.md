# Qoout | قُوت

[English](#english) · [العربية](#العربية)

## English

Qoout is an Islamic app for Android that brings the Quran, recitations, daily adhkar, prayer times, and an Islamic library together. It is built with Flutter and Dart, with native Kotlin components for notifications and home screen widgets.

**Version 1.6.79** · [Download for Android (APK)](https://github.com/ahmed0elshafey0/Qoout/releases/download/Qoout_v1_6_79/Qoout_v1_6_79.apk) · [All releases](https://github.com/ahmed0elshafey0/Qoout/releases)

### Features

| Section | What you can do |
| --- | --- |
| **Quran reader** | Read in the Madinah Mushaf layout, search verses, resume from your last position, save bookmarks and favorite verses, and plan a complete Quran reading (khatmah). |
| **Recitation and tafsir** | Listen to multiple reciters, download surah audio and tafsir, and explore verse-by-verse topics such as tajweed, Arabic grammar, and vocabulary. |
| **Prayer and qibla** | Calculate prayer times for your location, find the qibla direction, and configure adhan, pre-prayer, and iqama reminders. |
| **Adhkar and hadith** | Read morning, evening, Sunnah, and post-prayer adhkar, set reminders to send blessings upon the Prophet ﷺ, use a tasbeeh counter, and read the daily hadith. |
| **Library and radio** | Download books for offline reading and listen to Cairo Quran Radio and other Islamic stations. |
| **Daily tools** | Use the zakat calculator and Hijri and Gregorian calendars, add home screen widgets for prayer times, the date, and daily hadith, and customize the app theme and colors. |

### Offline use

When you first open the Quran reader, Qoout offers to download the page fonts. You can pause the download and resume it later. Once installed, you can read the Quran offline and access the books, tafsir, surah audio, and verse reference material you have downloaded. Live radio requires an internet connection.

From **Share Qoout**, select the downloads you want to transfer. On the other device, open **Import Qoout files** to add them to the app.

### Build on Windows

1. Set up Git, Flutter, and the Android SDK, then run `flutter doctor` to check your setup.
2. Clone the repository and open the folder containing `pubspec.yaml`.

   ```powershell
   git clone https://github.com/ahmed0elshafey0/Qoout.git
   cd Qoout
   ```

3. Connect an Android phone or start an emulator, then run `.\run_debug.bat` to launch the debug build.
4. Run `.\build_release.bat` to build a release APK. The script prepares the fonts and places the APK and update metadata in `release/`.

> To update an existing installation, use the same signing key and keep it outside the repository. Publish the update metadata that matches the APK so Qoout can verify its checksum before installation.

### Project structure

- `lib/` contains the Flutter interface and app logic.
- `android/` contains native Android components for features such as notifications and widgets.
- `assets/` contains bundled icons, fonts, and data.
- `test/` contains the project tests.

### Report an issue

Include the Qoout version, Android version, device model, and steps to reproduce the issue. [Open a GitHub issue](https://github.com/ahmed0elshafey0/Qoout/issues).

### Developer

**Ahmed Elshafey** · [GitHub](https://github.com/ahmed0elshafey0)

---

## العربية

### قُوت

تطبيق إسلامي لأندرويد يجمع المصحف والتلاوة والأذكار ومواقيت الصلاة والمكتبة الإسلامية في مكان واحد. بُني باستخدام Flutter وDart، مع مكوّنات Kotlin للتنبيهات وويدجت الشاشة الرئيسية.

**الإصدار 1.6.79** · [تحميل التطبيق لأندرويد (APK)](https://github.com/ahmed0elshafey0/Qoout/releases/download/Qoout_v1_6_79/Qoout_v1_6_79.apk) · [كل الإصدارات](https://github.com/ahmed0elshafey0/Qoout/releases)

### المزايا

| القسم | ما يتيحه التطبيق |
| --- | --- |
| **المصحف** | قراءة بصفحات مصحف المدينة، والبحث في الآيات، وحفظ آخر موضع للقراءة، وإضافة فواصل وآيات مفضّلة، وتنظيم الختمة. |
| **التلاوة والتفسير** | الاستماع لعدد من القرّاء، وتنزيل السور والتفاسير، والوصول إلى علوم الآية مثل التجويد والإعراب والمفردات. |
| **الصلاة والقبلة** | حساب المواقيت حسب الموقع، وتحديد اتجاه القبلة، وإعداد الأذان وتنبيهات اقتراب الصلاة والإقامة. |
| **الأذكار والحديث** | أذكار الصباح والمساء، وأذكار من السنة وبعد الصلاة، وتنبيهات الصلاة على النبي ﷺ، وعداد تسبيح، وحديث اليوم. |
| **المكتبة والراديو** | تنزيل الكتب وقراءتها دون إنترنت، والاستماع إلى إذاعة القرآن الكريم من القاهرة ومحطات إسلامية أخرى. |
| **أدوات يومية** | حاسبة الزكاة، وتقويم هجري وميلادي، وويدجت لمواقيت الصلاة والتاريخ وحديث اليوم، وتخصيص المظهر والألوان. |

### الاستخدام دون إنترنت

عند فتح المصحف أول مرة، يتيح قُوت تنزيل خطوط الصفحات. تقدر توقف التنزيل مؤقتًا وتستكمله لاحقًا. بعد اكتمال التنزيل، تقدر تقرأ المصحف وتفتح الكتب والتفاسير والسور وملفات علوم الآية اللي نزّلتها. بث الراديو يحتاج اتصالًا بالإنترنت.

من شاشة **مشاركة قُوت** تقدر تختار تنزيلاتك وتنقلها إلى جهاز آخر باستخدام خيار **استيراد ملفات قُوت**.

### تشغيل المشروع على Windows

1. جهّز Git وFlutter وAndroid SDK، وتحقق من إعدادها باستخدام `flutter doctor`.
2. انسخ المستودع وافتح مجلد المشروع الذي يحتوي على `pubspec.yaml`.

   ```powershell
   git clone https://github.com/ahmed0elshafey0/Qoout.git
   cd Qoout
   ```

3. وصّل هاتف أندرويد أو شغّل المحاكي، ثم نفّذ `.\run_debug.bat` لتشغيل نسخة التطوير.
4. لتجهيز إصدار APK عبر سكربت المشروع، نفّذ `.\build_release.bat`. السكربت يجهّز الخطوط ويُخرج ملف التطبيق وملف التحديث في مجلد `release/`.

> عند نشر تحديث لنسخة مثبتة بالفعل، استخدم مفتاح التوقيع الخاص بتلك النسخة واحتفظ به خارج المستودع. انشر ملف التحديث المطابق لملف APK المرفوع، لأن قُوت يتحقق من بصمته قبل التثبيت.

### بنية المشروع

- `lib/` يحتوي على واجهات Flutter ومنطق التطبيق.
- `android/` يحتوي على مكوّنات Android، ومنها التنبيهات والويدجت.
- `assets/` يحتوي على الأيقونات والخطوط والبيانات المضمّنة.
- `test/` يحتوي على اختبارات المشروع.

### الإبلاغ عن مشكلة

اذكر إصدار قُوت وإصدار أندرويد وموديل الجهاز وخطوات ظهور المشكلة. [افتح بلاغًا في GitHub Issues](https://github.com/ahmed0elshafey0/Qoout/issues).

### المطوّر

**Ahmed Elshafey** · [GitHub](https://github.com/ahmed0elshafey0)
