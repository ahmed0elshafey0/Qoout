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
if ($versionLine -notmatch '\+(\d+)') { throw 'Missing versionCode in pubspec.yaml.' }
$appVersionCode = [int]$Matches[1]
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
# Optional constrained build for diagnosis or ARM64-only distribution.
# By default, keep the project's original multi-ABI release behavior.
if ($env:QOOUT_TARGET_PLATFORM) {
    $targetPlatform = $env:QOOUT_TARGET_PLATFORM.Trim().ToLowerInvariant()
    $allowedPlatforms = @('android-arm', 'android-arm64', 'android-x64')
    if ($allowedPlatforms -notcontains $targetPlatform) {
        throw "Unsupported QOOUT_TARGET_PLATFORM: $targetPlatform. Expected android-arm, android-arm64 or android-x64."
    }
    $buildArguments += '--target-platform'
    $buildArguments += $targetPlatform
    Write-Warning "Single-ABI APK build: $targetPlatform. Other Android architectures will NOT be supported by this APK."
}
if ($env:QOOUT_UPDATE_MANIFEST_URL) {
    $buildArguments += "--dart-define=QOOUT_UPDATE_MANIFEST_URL=$($env:QOOUT_UPDATE_MANIFEST_URL)"
    Write-Host 'Using update manifest URL from QOOUT_UPDATE_MANIFEST_URL.' -ForegroundColor DarkGray
}
$keyRoot = if ($env:ANDROID_USER_HOME) { $env:ANDROID_USER_HOME } else { Join-Path $env:USERPROFILE '.android' }
$currentKey = Join-Path $keyRoot 'debug.keystore'
$backupKey = Join-Path $projectRoot 'signing-backup\debug.keystore'
if (!(Test-Path -LiteralPath $currentKey -PathType Leaf)) {
    throw 'Existing Qoout signing key not found. Restore the original signing key before building a release.'
}
if (Test-Path -LiteralPath $backupKey) {
    if (-not (Test-Path -LiteralPath $currentKey)) {
        throw 'The original signing key is missing. Restore your existing key from signing-backup before building.'
    }
    if ((Get-FileHash -LiteralPath $backupKey).Hash -ne (Get-FileHash -LiteralPath $currentKey).Hash) {
        throw 'Signing key differs from the saved original. Restore the original key to preserve installed-app updates.'
    }
}
function Invoke-QooutFlutterBuild {
    # Windows PowerShell may turn redirected native stderr into ErrorRecords.
    # Keep streaming the output and use Flutter's exit code to detect failure.
    $ErrorActionPreference = 'Continue'
    $expiredRedirect = $false
    $sqliteHook = $false
    & $flutterExecutable @buildArguments 2>&1 | ForEach-Object {
        $line = $_.ToString()
        Write-Host $line
        if ($line -match '618\s+jwt:expired') { $expiredRedirect = $true }
        if ($line -match 'simolus3/sqlite3\.dart/releases/download|Building assets for package:sqlite3') {
            $sqliteHook = $true
        }
    }
    return [pscustomobject]@{
        ExitCode = $LASTEXITCODE
        ExpiredSqliteRedirect = $expiredRedirect -and $sqliteHook
    }
}

Write-Host "Running: flutter $($buildArguments -join ' ')" -ForegroundColor Cyan
$buildResult = Invoke-QooutFlutterBuild
if ($buildResult.ExitCode -ne 0 -and $buildResult.ExpiredSqliteRedirect) {
    $originalPubspec = [IO.File]::ReadAllBytes($pubspecPath)
    if ([Text.Encoding]::UTF8.GetString($originalPubspec) -match '(?m)^hooks\s*:') {
        Write-Warning 'An existing pubspec hooks section prevents the automatic SQLite retry.'
    } else {
        # Retry the same upstream asset with a fresh release URL. The hook
        # still selects the ABI and verifies the binary against its checksum.
        $retryKey = [Guid]::NewGuid().ToString('N')
        $sqliteHookOverride = @'

hooks:
  user_defines:
    sqlite3:
      url_pattern: 'https://github.com/simolus3/sqlite3.dart/releases/download/$RELEASE_TAG/$FILENAME?qoout_retry=__NONCE__'

'@
        try {
            Write-Warning 'SQLite download redirect expired. Retrying with a fresh URL.'
            $override = $sqliteHookOverride.Replace('__NONCE__', $retryKey)
            [IO.File]::AppendAllText($pubspecPath, "`r`n$override", [Text.UTF8Encoding]::new($false))
            $buildResult = Invoke-QooutFlutterBuild
        } finally {
            [IO.File]::WriteAllBytes($pubspecPath, $originalPubspec)
        }
    }
}
if ($buildResult.ExitCode -ne 0) {
    throw "Flutter build failed with exit code $($buildResult.ExitCode). No APK was copied."
}

$possibleApks = @(
    (Join-Path $projectRoot 'build\app\outputs\flutter-apk\app-release.apk'),
    (Join-Path $projectRoot 'build\app\outputs\apk\release\app-release.apk')
)
$builtApk = $possibleApks | Where-Object { Test-Path $_ -PathType Leaf } | Select-Object -First 1
if (-not $builtApk) {
    throw 'Build completed, but the expected app-release.apk was not found in the standard Flutter/Gradle output folders.'
}

# Guard against accidentally publishing an APK that bundles the downloadable
# 604-page QCF font set. Inspect the APK itself so this catches stale Flutter
# asset caches as well as mistakes in the package patch.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$apkArchive = [System.IO.Compression.ZipFile]::OpenRead($builtApk)
try {
    $bundledQcfPageFonts = @($apkArchive.Entries | Where-Object {
        $_.FullName -match 'QCF4\d{3}_X-Regular\.woff$'
    })
    # The published download may have been renamed before being bundled.
    foreach ($entry in $apkArchive.Entries | Where-Object { $_.Length -eq 56437997 }) {
        $stream = $entry.Open()
        $hash = [Security.Cryptography.SHA256]::Create()
        try {
            $digest = [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-', '').ToLowerInvariant()
            if ($digest -eq 'b8a25bc99291f563916a3a693b2458f7c5cc8d5f6be9cb3aeb8b7be94e3b4621') {
                throw "The APK contains the downloadable Mushaf archive at $($entry.FullName)."
            }
        } finally { $hash.Dispose(); $stream.Dispose() }
    }
    $groups = $apkArchive.Entries | Group-Object -Property {
        if ($_.FullName -match '^lib/([^/]+)/') { "Native $($Matches[1])" }
        elseif ($_.FullName -match '\.(mp3|ogg|m4a|wav)$') { 'Audio' }
        elseif ($_.FullName -like 'assets/flutter_assets/*') { 'Flutter assets' }
        else { 'Other' }
    }
    foreach ($group in $groups) {
        $bytes = ($group.Group | Measure-Object -Property CompressedLength -Sum).Sum
        Write-Host ("{0}: {1:N2} MiB compressed" -f $group.Name, ($bytes / 1MB))
    }
    Write-Host ("APK total: {0:N2} MiB" -f ((Get-Item -LiteralPath $builtApk).Length / 1MB))
    if ($bundledQcfPageFonts.Count -gt 0) {
        throw "The built APK contains $($bundledQcfPageFonts.Count) downloadable QCF page fonts. They must stay outside the app package; build stopped before copying the APK."
    }
} finally {
    $apkArchive.Dispose()
}

New-Item -ItemType Directory -Path $releaseDirectory -Force | Out-Null
Copy-Item -LiteralPath $builtApk -Destination $finalApk -Force

# Publish this generated manifest with this exact APK; never use an empty hash.
$update = Get-Content -LiteralPath (Join-Path $projectRoot 'qoout_update.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($env:QOOUT_APK_URL) { $update.apkUrl = $env:QOOUT_APK_URL }
if ($update.latestVersion -ne $appVersion -or $update.versionCode -ne $appVersionCode -or !$update.releaseNotes.Count) {
    throw 'Update the release notes, APK URL and version in qoout_update.json for this build.'
}
$update.latestVersion = $appVersion
$update.versionCode = $appVersionCode
$update.apkSha256 = (Get-FileHash -LiteralPath $finalApk -Algorithm SHA256).Hash.ToLowerInvariant()
$update.releaseDate = Get-Date -Format 'yyyy-MM-dd'
$updateJson = $update | ConvertTo-Json -Depth 10
[IO.File]::WriteAllText((Join-Path $releaseDirectory 'qoout_update.json'), $updateJson, (New-Object Text.UTF8Encoding($false)))
[IO.File]::WriteAllText((Join-Path $projectRoot 'qoout_update.json'), $updateJson, (New-Object Text.UTF8Encoding($false)))
Write-Host 'After uploading the APK and before publishing its manifest, run tool\verify_release.ps1 -PreviousApk <previous published APK>.'
Write-Host 'Local update manifest created: release\qoout_update.json' -ForegroundColor Green

# Preserve the existing default signing key; never generate or replace a key here.
$keyRoot = if ($env:ANDROID_USER_HOME) { $env:ANDROID_USER_HOME } else { Join-Path $env:USERPROFILE '.android' }
$currentKey = Join-Path $keyRoot 'debug.keystore'
$backupDirectory = Join-Path $projectRoot 'signing-backup'
$backupKey = Join-Path $backupDirectory 'debug.keystore'
if (Test-Path -LiteralPath $currentKey) {
    New-Item -ItemType Directory -Path $backupDirectory -Force | Out-Null
    if (-not (Test-Path -LiteralPath $backupKey)) {
        Copy-Item -LiteralPath $currentKey -Destination $backupKey
        Write-Host 'Existing signing key backed up privately in signing-backup. Keep it safe; do not publish it.' -ForegroundColor Yellow
    }
}


Write-Host ''
Write-Host 'APK created successfully:' -ForegroundColor Green
Write-Host $finalApk -ForegroundColor Green
Write-Host "Release filename is stable across versions: $finalApkName" -ForegroundColor DarkGray
Write-Host 'The original Flutter build output was kept unchanged.' -ForegroundColor DarkGray
Write-Host ''
Write-Host 'Publish release\Qoout.apk together with release\qoout_update.json from THIS build.' -ForegroundColor Yellow
Write-Host 'Never upload an older or template qoout_update.json: the app rejects update files without a valid APK hash.' -ForegroundColor Yellow
Write-Host 'Keep a private copy of signing-backup\debug.keystore OUTSIDE this project folder and never put it in a shared ZIP.' -ForegroundColor Yellow
