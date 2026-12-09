# Optional pre-release quality gate. It does not change any project file.
# Usage: powershell -ExecutionPolicy Bypass -File tool\quality_check.ps1
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $projectRoot

$flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
if ($flutterCommand) {
    $flutterExecutable = $flutterCommand.Source
} elseif (Test-Path 'C:\src\flutter\bin\flutter.bat') {
    $flutterExecutable = 'C:\src\flutter\bin\flutter.bat'
} else {
    throw 'Flutter was not found in PATH or at C:\src\flutter\bin\flutter.bat.'
}

& (Join-Path $projectRoot 'apply_qcf_performance_patch.ps1')
& (Join-Path $projectRoot 'prepare_fonts.ps1')
& $flutterExecutable pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed.' }

# Only real errors fail the check; existing infos and warnings are listed but do not block.
& $flutterExecutable analyze --no-fatal-infos --no-fatal-warnings
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze reported errors.' }

& $flutterExecutable test
if ($LASTEXITCODE -ne 0) { throw 'flutter test failed.' }

Write-Host 'Quality check passed.' -ForegroundColor Green
