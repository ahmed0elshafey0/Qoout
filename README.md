# 🌙 Qoout App

<div align="center">
  <!-- Add your logo link here -->
  <img src="assets/images/logo.png" alt="Qoout Logo" width="150">
  
  <p><b>Your daily companion for the Holy Quran, Prayer Times, and Islamic Books.</b></p>
</div>

**Qoout** is a comprehensive Islamic application built with **Flutter**. The app is designed to deliver an exceptional user experience, with a heavy focus on buttery-smooth performance, accurate Othmani script rendering, and professional memory management.

---

## ✨ Key Features

### 📖 The Holy Quran (Optimized Reading Experience)
* **Accurate Othmani Script:** Utilizes King Fahd Complex (QCF) fonts for high-quality verse rendering.
* **Ultra-Smooth Performance:** Seamless page swiping with zero UI jank or memory leaks, achieved through advanced rendering engine optimizations.
* **Adaptive Themes:** Full support for Dark/Light modes with dynamic, eye-friendly colors for text and verse markers (Gold/Orange).
* **Verse Overlap Prevention:** Implements a highly precise "Single TextSpan" algorithm (Skoon method) and zero-width non-joiners to prevent complex Othmani fonts from overlapping.

### 🕌 Prayer Times & Azan (Azan Module)
* **Accurate Calculations:** A fully integrated system to calculate prayer times based on geolocation.
* **Background Notifications:** Reliable, background-processed alerts for Azan and Iqamah (handled by a structurally isolated `azan` module).

### 📚 Islamic Library
* **Download Management:** A dedicated and efficient system for downloading Islamic literature.
* **Offline Reading:** Browse and read downloaded books seamlessly without an internet connection.

---

## 🛠️ Tech Stack

* **Framework & Language:** Flutter & Dart.
* **Rendering Engine:** **Skia** (Impeller is intentionally disabled on Android to ensure pixel-perfect rendering of complex QCF fonts).
* **State Management:** [Add your state management here, e.g., Provider, Riverpod, or Bloc].
* **Fonts:** QCF (Quran Complex Fonts).

---

## 📱 Screenshots
<p align="center">
  <img src="link_to_quran_image" width="200"/>
  <img src="link_to_azan_image" width="200"/>
  <img src="link_to_library_image" width="200"/>
</p>

---

## ⚙️ Getting Started (Local Development)

This project has been heavily engineered for maximum performance, requiring a specific setup for the Quran package before running. Please follow these steps carefully:

### Prerequisites:
* Flutter SDK (Version [Add your version, e.g., 3.19.0] or newer).
* Windows Environment (required to run the initial setup PowerShell script).

### Installation Steps:
1. **Clone the repository:**
   ```bash
   git clone [https://github.com/YourUsername/qoout.git](https://github.com/YourUsername/qoout.git)
   cd qoout