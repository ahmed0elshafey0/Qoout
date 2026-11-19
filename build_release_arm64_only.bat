@echo off
setlocal
cd /d "%~dp0"
echo ==========================================
echo    Qoout - ARM64 Diagnostic Release Build
echo ==========================================
echo NOTE: This APK is for 64-bit ARM Android devices ONLY.
echo The standard build_release.bat remains compatible with the original Android ABIs.
echo.
set "QOOUT_TARGET_PLATFORM=android-arm64"
call "%~dp0build_release.bat"
exit /b %ERRORLEVEL%
