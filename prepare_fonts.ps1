$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$assetRoot = Join-Path $projectRoot 'assets\fonts'
$licenseRoot = Join-Path $assetRoot 'licenses'
New-Item -ItemType Directory -Path $licenseRoot -Force | Out-Null

function Test-ValidFontFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    $file = Get-Item -LiteralPath $Path
    if ($file.Length -lt 8000) { return $false }
    $stream = [System.IO.File]::OpenRead($Path)
    try {
        $header = New-Object byte[] 4
        [void]$stream.Read($header, 0, 4)
        $signature = [BitConverter]::ToString($header)
        return ($signature -eq '00-01-00-00' -or $signature -eq '4F-54-54-4F' -or $signature -eq '74-72-75-65')
    } finally { $stream.Dispose() }
}

function Get-FontAsset([string]$Url, [string]$RelativePath, [string]$Description) {
    $destination = Join-Path $projectRoot $RelativePath
    $directory = Split-Path -Parent $destination
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    if (Test-ValidFontFile $destination) {
        Write-Host "Already present: $Description" -ForegroundColor DarkGray
        return
    }
    $temporary = "$destination.download"
    Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
    Write-Host "Downloading: $Description" -ForegroundColor Cyan
    try {
        Invoke-WebRequest -Uri $Url -OutFile $temporary -UseBasicParsing -MaximumRedirection 5
        if (-not (Test-ValidFontFile $temporary)) { throw "Invalid TTF/OTF content returned by $Url" }
        Move-Item -LiteralPath $temporary -Destination $destination -Force
    } catch {
        Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
        throw "Could not prepare $Description. Check the internet connection and retry. Details: $($_.Exception.Message)"
    }
}

function Get-FontLicense([string]$Url, [string]$FileName) {
    $destination = Join-Path $licenseRoot $FileName
    if ((Test-Path -LiteralPath $destination -PathType Leaf) -and ((Get-Item -LiteralPath $destination).Length -gt 500)) { return }
    Write-Host "Downloading license: $FileName" -ForegroundColor DarkCyan
    Invoke-WebRequest -Uri $Url -OutFile $destination -UseBasicParsing -MaximumRedirection 5
    if ((Get-Item -LiteralPath $destination).Length -lt 500) { throw "The license file appears incomplete: $FileName" }
}

# Tajawal, Cairo, plus the five additional Arabic font families selected for Qoout.
$fonts = @(
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/tajawal/Tajawal-Regular.ttf'; Path='assets/fonts/tajawal/Tajawal-Regular.ttf'; Name='Tajawal Regular' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/tajawal/Tajawal-Bold.ttf'; Path='assets/fonts/tajawal/Tajawal-Bold.ttf'; Name='Tajawal Bold' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/cairo/Cairo%5Bslnt%2Cwght%5D.ttf'; Path='assets/fonts/cairo/Cairo-variable.ttf'; Name='Cairo variable' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/ibmplexsansarabic/IBMPlexSansArabic-Regular.ttf'; Path='assets/fonts/ibm_plex_sans_arabic/IBMPlexSansArabic-Regular.ttf'; Name='IBM Plex Sans Arabic Regular' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/ibmplexsansarabic/IBMPlexSansArabic-Medium.ttf'; Path='assets/fonts/ibm_plex_sans_arabic/IBMPlexSansArabic-Medium.ttf'; Name='IBM Plex Sans Arabic Medium' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/ibmplexsansarabic/IBMPlexSansArabic-SemiBold.ttf'; Path='assets/fonts/ibm_plex_sans_arabic/IBMPlexSansArabic-SemiBold.ttf'; Name='IBM Plex Sans Arabic SemiBold' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/ibmplexsansarabic/IBMPlexSansArabic-Bold.ttf'; Path='assets/fonts/ibm_plex_sans_arabic/IBMPlexSansArabic-Bold.ttf'; Name='IBM Plex Sans Arabic Bold' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/readexpro/ReadexPro%5BHEXP%2Cwght%5D.ttf'; Path='assets/fonts/readex_pro/ReadexPro-variable.ttf'; Name='Readex Pro variable' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/alexandria/Alexandria%5Bwght%5D.ttf'; Path='assets/fonts/alexandria/Alexandria-variable.ttf'; Name='Alexandria variable' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/almarai/Almarai-Regular.ttf'; Path='assets/fonts/almarai/Almarai-Regular.ttf'; Name='Almarai Regular' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/almarai/Almarai-Bold.ttf'; Path='assets/fonts/almarai/Almarai-Bold.ttf'; Name='Almarai Bold' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/elmessiri/ElMessiri%5Bwght%5D.ttf'; Path='assets/fonts/el_messiri/ElMessiri-variable.ttf'; Name='El Messiri variable' }
)
foreach ($font in $fonts) { Get-FontAsset -Url $font.Url -RelativePath $font.Path -Description $font.Name }

# Android home-screen widgets are native RemoteViews, so Flutter's bundled font
# cannot be applied to them directly. Copy the same Cairo TTF into Android res/font.
$cairoAsset = Join-Path $projectRoot 'assets\fonts\cairo\Cairo-variable.ttf'
$androidFontDirectory = Join-Path $projectRoot 'android\app\src\main\res\font'
New-Item -ItemType Directory -Path $androidFontDirectory -Force | Out-Null
if (-not (Test-ValidFontFile $cairoAsset)) {
    throw "Cairo font is missing or invalid: $cairoAsset"
}
Copy-Item -LiteralPath $cairoAsset -Destination (Join-Path $androidFontDirectory 'cairo.ttf') -Force
Write-Host 'Cairo font installed for native Android widgets.' -ForegroundColor Green

$licenses = @(
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/tajawal/OFL.txt'; File='Tajawal-OFL.txt' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/cairo/OFL.txt'; File='Cairo-OFL.txt' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/ibmplexsansarabic/OFL.txt'; File='IBM-Plex-Sans-Arabic-OFL.txt' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/readexpro/OFL.txt'; File='Readex-Pro-OFL.txt' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/alexandria/OFL.txt'; File='Alexandria-OFL.txt' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/almarai/OFL.txt'; File='Almarai-OFL.txt' },
    @{ Url='https://raw.githubusercontent.com/google/fonts/main/ofl/elmessiri/OFL.txt'; File='El-Messiri-OFL.txt' }
)
foreach ($license in $licenses) { Get-FontLicense -Url $license.Url -FileName $license.File }

Write-Host ''
Write-Host 'All Qoout Arabic fonts and their licenses are ready.' -ForegroundColor Green
Write-Host 'Next run: flutter pub get' -ForegroundColor Green
