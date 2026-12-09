$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$packageDirectory = Join-Path $projectRoot 'packages\qcf_quran'
$outputDirectory = Split-Path -Parent $projectRoot
$archivePath = Join-Path $outputDirectory 'Qoout_qcf_quran_inspection.zip'
$reportPath = Join-Path $outputDirectory 'Qoout_qcf_quran_inventory.txt'

if (-not (Test-Path -LiteralPath $packageDirectory -PathType Container)) {
    throw "Package folder not found: $packageDirectory. Ensure packages\qcf_quran exists beside lib and android."
}

$files = @(Get-ChildItem -LiteralPath $packageDirectory -File -Recurse | Sort-Object FullName)
if ($files.Count -eq 0) {
    throw "Package folder is empty: $packageDirectory"
}

$packageBytes = ($files | Measure-Object -Property Length -Sum).Sum
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('qcf_quran package')
$lines.Add('Path: packages/qcf_quran')
$lines.Add("Uncompressed size: $packageBytes bytes")
$lines.Add('')
$lines.Add('Files sorted by path with size and SHA-256')
foreach ($file in $files) {
    $relativePath = $file.FullName.Substring($projectRoot.Length).TrimStart('\', '/').Replace('\', '/')
    $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $lines.Add(('{0,12}  {1}  {2}' -f $file.Length, $hash, $relativePath))
}
[IO.File]::WriteAllLines($reportPath, $lines, [Text.UTF8Encoding]::new($false))

if (Test-Path -LiteralPath $archivePath) {
    Remove-Item -LiteralPath $archivePath -Force
}
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::Open($archivePath, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in $files) {
        $relativePath = $file.FullName.Substring($projectRoot.Length).TrimStart('\', '/').Replace('\', '/')
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $archive,
            $file.FullName,
            $relativePath,
            [IO.Compression.CompressionLevel]::Optimal
        )
    }
} finally {
    $archive.Dispose()
}

$archiveHash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
$archiveSize = (Get-Item -LiteralPath $archivePath).Length
Write-Host "Created ZIP: $archivePath"
Write-Host "Created inventory: $reportPath"
Write-Host ("ZIP size: {0:N2} MB" -f ($archiveSize / 1MB))
Write-Host "SHA-256: $archiveHash"
