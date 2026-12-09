@echo off
setlocal
pushd "%~dp0" || exit /b 1

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0apply_qcf_performance_patch.ps1"
if errorlevel 1 goto :failed

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0prepare_fonts.ps1"
if errorlevel 1 goto :failed

if /I "%~1"=="--prepare-only" goto :prepared

where flutter >nul 2>nul
if not errorlevel 1 (
  call flutter run --debug %*
) else (
  call "C:\src\flutter\bin\flutter.bat" run --debug %*
)
set "result=%errorlevel%"
goto :done

:prepared
echo Qoout is ready for a debug launch from Android Studio.
set "result=0"
goto :done

:failed
set "result=%errorlevel%"
echo Debug setup failed. See the error above.

:done
popd
exit /b %result%
