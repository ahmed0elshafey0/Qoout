@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0prepare_fonts.ps1"
if errorlevel 1 (
  echo.
  echo Font preparation failed. Check your internet connection and read the error above.
  pause
  exit /b 1
)
echo.
echo Fonts are ready. You can now run flutter pub get and start Qoout.
pause
