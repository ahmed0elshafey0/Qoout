# Creates a shareable source ZIP next to the project folder and leaves out secrets
# and build output (signing keys, signing-backup, build, release, generated packages).
# Usage: powershell -ExecutionPolicy Bypass -File tool\make_source_zip.ps1 [-Light]
# -Light leaves out local MP3s and fonts while keeping the sounds folder structure.
param([switch]$Light)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$projectRoot = (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)).TrimEnd('\', '/')
$versionLine = Get-Content (Join-Path $projectRoot 'pubspec.yaml') | Where-Object { $_ -match '^\s*version\s*:' } | Select-Object -First 1
if ($versionLine -notmatch '(\d+\.\d+\.\d+)') { throw 'Could not read the version from pubspec.yaml.' }
$versionTag = $Matches[1] -replace '\.', '_'
$output = Join-Path (Split-Path -Parent $projectRoot) "Qoout_v$versionTag.zip"

$excludedAnywhere = @('build', '.dart_tool', '.gradle', '.idea', '.git', 'signing-backup')
$excludedTopLevel = @('release', 'packages')
$excludedTopLevel += @('azan', 'sound')
$excludedNames = @('*.keystore', '*.jks', 'key.properties', 'local.properties', 'qoout_audio_inventory*.txt', 'qoout_audio_files*.zip')

$files = Get-ChildItem -LiteralPath $projectRoot -Recurse -File -Force | Where-Object {
    $relative = $_.FullName.Substring($projectRoot.Length).TrimStart('\', '/')
    $segments = $relative -split '[\\/]'
    $directories = if ($segments.Count -gt 1) { $segments[0..($segments.Count - 2)] } else { @() }
    if ($directories | Where-Object { $excludedAnywhere -contains $_ }) { return $false }
    if ($directories.Count -gt 0 -and ($excludedTopLevel -contains $directories[0])) { return $false }
    if ($Light -and $relative -like 'assets*fonts*') { return $false }
    if ($Light -and $segments[0] -eq 'sounds' -and $_.Extension -eq '.mp3') { return $false }
    foreach ($pattern in $excludedNames) { if ($_.Name -like $pattern) { return $false } }
    return $true
}

if (Test-Path -LiteralPath $output) { Remove-Item -LiteralPath $output -Force }
$zip = [System.IO.Compression.ZipFile]::Open($output, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($projectRoot.Length).TrimStart('\', '/') -replace '\\', '/'
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $file.FullName, "Qoout/$relative", [System.IO.Compression.CompressionLevel]::Optimal)
    }
} finally {
    $zip.Dispose()
}
Write-Host "Source ZIP created: $output" -ForegroundColor Green
