## 🚀 Welcome to Qoout App (قُوت) - First Stable Release

We are excited to announce the first stable release of the **Qoout** app! This version brings a highly optimized, buttery-smooth Islamic app experience, featuring precise Othmani script rendering, accurate prayer times, and an offline Islamic library.

### ✨ Key Features in this Release:
* **📖 The Holy Quran:** Full Quran reading experience using authentic King Fahd Complex (QCF) fonts.
* **🎨 Adaptive Themes:** Intelligent Dark/Light mode support with beautiful dynamic colors (Gold/Orange verse markers and crisp White/Black text).
* **🕌 Prayer Times & Azan:** Accurate geo-based prayer times with reliable background Azan notifications.
* **📚 Islamic Library:** Built-in module to download and read Islamic books offline.

### 🛠️ Performance & Technical Optimizations:
This release includes heavy engineering to ensure the app runs flawlessly on all devices:
* **Zero Verse Overlap:** Implemented the Skoon-compatible "Single TextSpan" method with zero-width non-joiners (`\u200A`) to completely prevent complex QCF fonts from overlapping.
* **Memory Leak Fixed:** Upgraded the rendering engine to properly dispose of `GestureRecognizer` instances per Ayah, preventing crashes during long reading sessions.
* **Silky Smooth Swiping:** Removed nested scrolling conflicts and enforced `pageSnapping` for immediate, lag-free page turns.
* **Responsive Layout:** Added a dynamic 1.2 cm top clearance for the Mushaf view to perfectly adapt to different screen sizes.

### 📦 Installation
1. Download the `app-release.apk` file attached below under **Assets**.
2. Open the downloaded file on your Android device.
3. If prompted, allow your device to "Install unknown apps" from your browser or file manager.
4. Install and enjoy the app!