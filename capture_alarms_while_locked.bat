@echo off
setlocal EnableExtensions
where adb >nul 2>&1
if errorlevel 1 (
 echo ADB not found. Install Android Platform Tools or add adb to PATH.
 pause
 exit /b 1
)
adb get-state >nul 2>&1
if errorlevel 1 (
 echo Connect a phone with USB debugging enabled and authorize the PC.
 pause
 exit /b 1
)
for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set stamp=%%T
set "out=%~dp0alarm_capture_%stamp%"
mkdir "%out%" >nul 2>&1

echo Capturing Qoout Android scheduler state. DO NOT OPEN QOOUT YET.
adb logcat -b crash -d -v threadtime > "%out%\crash_buffer.txt" 2>&1
adb shell date > "%out%\device_time.txt" 2>&1
adb shell dumpsys deviceidle > "%out%\deviceidle.txt" 2>&1
adb shell dumpsys alarm > "%out%\alarm.txt" 2>&1
adb shell dumpsys jobscheduler > "%out%\jobscheduler.txt" 2>&1
adb shell cmd appops get com.qoout.app > "%out%\appops.txt" 2>&1
adb shell dumpsys package com.qoout.app > "%out%\package.txt" 2>&1
adb shell dumpsys activity exit-info com.qoout.app > "%out%\process_exits.txt" 2>&1
adb shell dumpsys power > "%out%\power.txt" 2>&1
adb logcat -d -v threadtime -s QooutDhikrReminder:V QooutSchedule:V QooutBootRestore:V QooutAdhan:V QooutAdhanPlayback:V QooutSpokenReminder:V AndroidRuntime:E *:S > "%out%\qoout_logcat.txt" 2>&1

echo.
echo Saved diagnostic files in:
echo %out%
echo.
echo NOTE: dumpsys and logcat may contain app names, device details or other private data.
echo Review or redact before sharing. Repeat after 20-30 minutes without opening Qoout.
pause
