@echo off
setlocal
where adb >nul 2>nul
if errorlevel 1 (
  echo ERROR: adb not found. Install Android SDK Platform Tools and add adb to PATH.
  pause
  exit /b 1
)
echo Connect Android device with USB debugging and authorize this PC.
adb devices
echo.
echo Press a key to clear the existing logs, then reproduce the radio crash on phone.
pause >nul
adb logcat -c
if errorlevel 1 (
  echo Could not clear the device logs. Check USB authorization.
  pause
  exit /b 1
)
echo Reproduce crash now, then press a key to save radio_crash_logcat.txt.
pause >nul
adb logcat -d -b main -b system -b crash -v time > "%~dp0radio_crash_logcat.txt"
echo Saved: %~dp0radio_crash_logcat.txt
echo IMPORTANT: Review the log for private data before sharing it.
pause
