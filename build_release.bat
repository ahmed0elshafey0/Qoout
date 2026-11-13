@echo off
setlocal
cd /d "%~dp0"
echo ==========================================
echo       Qoout - Release APK Builder
echo ==========================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0build_release.ps1"
if errorlevel 1 (
    echo.
    echo Release build failed. Read the error above.
    pause
    exit /b 1
)
echo.
echo Done. Check release\Qoout.apk for the generated APK.
exit /b 0
