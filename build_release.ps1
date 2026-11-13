$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $projectRoot

$pubspecPath = Join-Path $projectRoot 'pubspec.yaml'
if (-not (Test-Path $pubspecPath)) {
    throw "pubspec.yaml was not found: $pubspecPath"
}

# The hadith database must be downloaded on demand and must never be bundled in the APK.
$dbAssetEntries = Select-String -Path $pubspecPath -Pattern '^\s*-\s*db[\\/]'
if ($dbAssetEntries) {
    throw 'Database assets are still registered in pubspec.yaml. Remove all db/ entries from the Flutter assets list before building the release.'
}

$metadataAssetEntries = Select-String -Path $pubspecPath -Pattern '^\s*-\s*assets/data/books_metadata\.json\s*$'
if ($metadataAssetEntries) {
    throw 'The dynamic book metadata catalog must not be bundled in the APK. It is downloaded from Google Drive and cached locally.'
}

$versionLine = Get-Content $pubspecPath | Where-Object { $_ -match '^\s*version\s*:' } | Select-Object -First 1
if (-not $versionLine -or $versionLine -notmatch '^\s*version\s*:\s*["'']?(\d+\.\d+\.\d+)') {
    throw 'Could not read the app version from pubspec.yaml. Expected format: version: MAJOR.MINOR.PATCH+BUILD'
}
$appVersion = $Matches[1]
$manifestPath = Join-Path $projectRoot 'android\app\src\main\AndroidManifest.xml'
$manifestText = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8
if ($manifestText -notmatch '(?s)<meta-data\s+android:name="io\.flutter\.embedding\.android\.EnableImpeller"\s+android:value="false"\s*/>') {
    throw 'Impeller must remain disabled. Add io.flutter.embedding.android.EnableImpeller=false inside the main <application> before building.'
}
$finalApkName = 'Qoout.apk'
$releaseDirectory = Join-Path $projectRoot 'release'
$finalApk = Join-Path $releaseDirectory $finalApkName

# Remove an older output first so a failed build cannot leave a stale Qoout.apk
# that could accidentally be uploaded as the new release.
if (Test-Path $finalApk -PathType Leaf) {
    Remove-Item -LiteralPath $finalApk -Force
}

$flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
if ($flutterCommand) {
    $flutterExecutable = $flutterCommand.Source
} else {
    $defaultFlutter = 'C:\src\flutter\bin\flutter.bat'
    if (-not (Test-Path $defaultFlutter)) {
        throw 'Flutter was not found in PATH or at C:\src\flutter\bin\flutter.bat. Add Flutter to PATH or edit this script.'
    }
    $flutterExecutable = $defaultFlutter
}

# Patch the hosted qcf_quran renderer locally before building. The patch preserves
# all public API signatures and QCF text/font styling; it indexes verse/page data,
# applies the measured responsive top clearance, removes redundant nested
# vertical scrollables, disposes per-verse recognizers, and caches one viewport before/after the current page.
$qcfPerformancePatch = Join-Path $projectRoot 'apply_qcf_performance_patch.ps1'
if (Test-Path $qcfPerformancePatch) {
    Write-Host 'Preparing optimized QCF renderer...' -ForegroundColor Cyan
    & $qcfPerformancePatch
    if ($LASTEXITCODE -ne 0) {
        throw "QCF performance preparation failed with exit code $LASTEXITCODE."
    }
}

$fontPreparationScript = Join-Path $projectRoot 'prepare_fonts.ps1'
if (Test-Path $fontPreparationScript) {
    Write-Host 'Preparing bundled Arabic fonts...' -ForegroundColor Cyan
    & $fontPreparationScript
}

Write-Host ''
Write-Host "Qoout release build - version $appVersion" -ForegroundColor Cyan
$buildArguments = @('build', 'apk', '--release')
if ($env:QOOUT_UPDATE_MANIFEST_URL) {
    $buildArguments += "--dart-define=QOOUT_UPDATE_MANIFEST_URL=$($env:QOOUT_UPDATE_MANIFEST_URL)"
    Write-Host 'Using update manifest URL from QOOUT_UPDATE_MANIFEST_URL.' -ForegroundColor DarkGray
}
Write-Host "Running: flutter $($buildArguments -join ' ')" -ForegroundColor Cyan
& $flutterExecutable @buildArguments
if ($LASTEXITCODE -ne 0) {
    throw "Flutter build failed with exit code $LASTEXITCODE. No APK was copied."
}

$possibleApks = @(
    (Join-Path $projectRoot 'build\app\outputs\flutter-apk\app-release.apk'),
    (Join-Path $projectRoot 'build\app\outputs\apk\release\app-release.apk')
)
$builtApk = $possibleApks | Where-Object { Test-Path $_ -PathType Leaf } | Select-Object -First 1
if (-not $builtApk) {
    throw 'Build completed, but the expected app-release.apk was not found in the standard Flutter/Gradle output folders.'
}

New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
Copy-Item -LiteralPath $builtApk -Destination $finalApk -Force

Write-Host ''
Write-Host 'APK created successfully:' -ForegroundColor Green
Write-Host $finalApk -ForegroundColor Green
Write-Host "Release filename is stable across versions: $finalApkName" -ForegroundColor DarkGray
Write-Host 'The original Flutter build output was kept unchanged.' -ForegroundColor DarkGray
