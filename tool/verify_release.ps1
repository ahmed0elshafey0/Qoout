param([Parameter(Mandatory=$true)][string]$PreviousApk)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$release = Join-Path $root 'release'
$manifest = Get-Content -Raw -Encoding UTF8 (Join-Path $release 'qoout_update.json') | ConvertFrom-Json
$local = Join-Path $release 'Qoout.apk'
$expected = (Get-FileHash -Algorithm SHA256 -LiteralPath $local).Hash
if ($expected -ne $manifest.apkSha256) { throw 'Local APK and manifest differ.' }
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
$signer = Get-ChildItem -Path (Join-Path $sdk 'build-tools\*\apksigner.bat') | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$signer) { throw 'Android build-tools apksigner was not found.' }
function Get-SigningDigest([string]$apk) {
    $details = & $signer.FullName verify --print-certs $apk
    if ($LASTEXITCODE -ne 0) { throw "APK verification failed: $apk" }
    $line = $details | Select-String '^Signer #1 certificate SHA-256 digest: ([0-9a-fA-F]{64})$' | Select-Object -First 1
    if (!$line) { throw "Cannot read APK signing certificate: $apk" }
    return $line.Matches[0].Groups[1].Value
}
if ((Get-SigningDigest $PreviousApk) -ne (Get-SigningDigest $local)) { throw 'APK signer differs from your previous published APK.' }
$remote = [IO.Path]::GetTempFileName()
try {
    if (([uri]$manifest.apkUrl).Scheme -ne 'https') { throw 'An HTTPS release URL is required.' }
    Invoke-WebRequest -UseBasicParsing -Uri $manifest.apkUrl -OutFile $remote
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $remote).Hash -ne $expected) { throw 'Published APK differs from local build. Check upload and apkUrl before publishing the manifest.' }
    Write-Host 'Verified published APK, manifest hash and signing continuity.' -ForegroundColor Green
} finally { Remove-Item -LiteralPath $remote -Force }
