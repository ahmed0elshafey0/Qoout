$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $projectRoot

function Get-FlutterExecutable {
    $command = Get-Command flutter -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    $defaultFlutter = 'C:\src\flutter\bin\flutter.bat'
    if (Test-Path $defaultFlutter) { return $defaultFlutter }
    throw 'Flutter was not found in PATH or C:\src\flutter\bin\flutter.bat.'
}

function Write-Utf8NoBom([string]$Path, [string]$Content) {
    $encoding = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $encoding)
}

function Find-CachedQcfPackage {
    $cacheRoots = @()
    if ($env:PUB_CACHE) { $cacheRoots += $env:PUB_CACHE }
    if ($env:LOCALAPPDATA) { $cacheRoots += (Join-Path $env:LOCALAPPDATA 'Pub\Cache') }
    if ($env:APPDATA) { $cacheRoots += (Join-Path $env:APPDATA 'Pub\Cache') }

    foreach ($cacheRoot in ($cacheRoots | Select-Object -Unique)) {
        $candidate = Join-Path $cacheRoot 'hosted\pub.dev\qcf_quran-0.0.5'
        if (Test-Path (Join-Path $candidate 'lib\qcf_quran.dart')) {
            return $candidate
        }
    }
    return $null
}

# Replace one complete top-level Dart function. This locates the function body
# after the closing parameter list and balances its braces; it deliberately does
# not use a line-based regex (which previously stopped at the `}` of `}) {` in
# named-parameter declarations and left an orphan `) {` in the generated file).
function Replace-DartFunction {
    param(
        [string]$Source,
        [string]$FunctionName,
        [string]$Replacement
    )

    $pattern = '(?m)^(?:String|int)\s+' + [regex]::Escape($FunctionName) + '\s*\('
    $match = [regex]::Match($Source, $pattern)
    if (-not $match.Success) {
        throw "Could not find Dart function '$FunctionName'."
    }

    $bodyMarker = $Source.IndexOf(') {', $match.Index, [System.StringComparison]::Ordinal)
    if ($bodyMarker -lt 0) {
        throw "Could not locate the body of Dart function '$FunctionName'."
    }
    $bodyOpen = $bodyMarker + 2
    $depth = 0
    $bodyEnd = -1

    for ($i = $bodyOpen; $i -lt $Source.Length; $i++) {
        $character = $Source[$i]
        if ($character -eq '{') {
            $depth++
        } elseif ($character -eq '}') {
            $depth--
            if ($depth -eq 0) {
                $bodyEnd = $i
                break
            }
        }
    }

    if ($bodyEnd -lt 0) {
        throw "Could not find the closing brace for Dart function '$FunctionName'."
    }

    return $Source.Substring(0, $match.Index) + $Replacement + $Source.Substring($bodyEnd + 1)
}

$flutterExecutable = Get-FlutterExecutable
$packageRoot = Join-Path $projectRoot 'packages\qcf_quran'
$packageSource = Join-Path $packageRoot 'lib\qcf_quran.dart'
$pageViewSource = Join-Path $packageRoot 'lib\src\quran_pageview.dart'
$pageRendererSource = Join-Path $packageRoot 'lib\src\qcf_page.dart'
$pubspecPath = Join-Path $projectRoot 'pubspec.yaml'

# Always rebuild the local fork from the pristine hosted package before patching.
# This also repairs an already-created local fork if a previous patch attempt was
# interrupted or generated malformed Dart code.
$cachedPackage = Find-CachedQcfPackage
if (-not $cachedPackage) {
    Write-Host 'Resolving qcf_quran 0.0.5 from pub.dev...' -ForegroundColor Cyan
    $pubspecText = Get-Content -LiteralPath $pubspecPath -Raw -Encoding UTF8
    $pubspecText = [regex]::Replace(
        $pubspecText,
        '(?m)^  qcf_quran:\s*\r?\n\s+path:\s+packages/qcf_quran\s*$',
        '  qcf_quran: ^0.0.5',
        1
    )
    Write-Utf8NoBom $pubspecPath $pubspecText
    & $flutterExecutable pub get
    if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed ($LASTEXITCODE)." }
    $cachedPackage = Find-CachedQcfPackage
}

if (-not $cachedPackage) {
    throw 'qcf_quran 0.0.5 was not found in the Pub cache after flutter pub get.'
}

if (Test-Path $packageRoot) {
    Remove-Item -LiteralPath $packageRoot -Recurse -Force
}
New-Item -ItemType Directory -Path $packageRoot -Force | Out-Null

foreach ($entry in @('lib', 'assets')) {
    $source = Join-Path $cachedPackage $entry
    if (Test-Path $source) {
        $destination = Join-Path $packageRoot $entry
        New-Item -ItemType Directory -Path $destination -Force | Out-Null
        Copy-Item -Path (Join-Path $source '*') -Destination $destination -Recurse -Force
    }
}
foreach ($entry in @('pubspec.yaml', 'LICENSE')) {
    $source = Join-Path $cachedPackage $entry
    if (Test-Path $source) {
        Copy-Item -LiteralPath $source -Destination $packageRoot -Force
    }
}

# QCF page fonts are downloaded on demand and must not be copied into the APK.
$qcfPageFonts = Join-Path $packageRoot 'assets\fonts\qcf4'
if (Test-Path -LiteralPath $qcfPageFonts) {
    Remove-Item -LiteralPath $qcfPageFonts -Recurse -Force
}
$packagePubspec = Join-Path $packageRoot 'pubspec.yaml'
$packagePubspecText = Get-Content -LiteralPath $packagePubspec -Raw -Encoding UTF8
$packagePubspecText = $packagePubspecText.Replace('    - assets/', '    - assets/mainframe.png')
# Remove every page-font family block, regardless of quoted family names or
# slash direction in the upstream YAML. The page fonts are downloaded at
# runtime and must never become Flutter assets in the release APK.
$packagePubspecLines = $packagePubspecText -split '\r?\n'
$filteredPackagePubspecLines = [System.Collections.Generic.List[string]]::new()
$skipQcfPageFontBlock = $false
foreach ($line in $packagePubspecLines) {
    if ($line -match '^\s{4}-\s*family:\s*["'']?QCF_P\d{3}["'']?\s*$') {
        $skipQcfPageFontBlock = $true
        continue
    }
    if ($skipQcfPageFontBlock -and $line -match '^\s{4}-\s*family:') {
        $skipQcfPageFontBlock = $false
    }
    if (-not $skipQcfPageFontBlock) {
        $filteredPackagePubspecLines.Add($line)
    }
}
$packagePubspecText = $filteredPackagePubspecLines -join "`r`n"
Write-Utf8NoBom $packagePubspec $packagePubspecText

$bundledQcfPageFonts = @(Get-ChildItem -LiteralPath $packageRoot -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^QCF4\d{3}_X-Regular\.woff$' })
if ($bundledQcfPageFonts.Count -gt 0 -or $packagePubspecText -match 'QCF_P\d{3}|QCF4\d{3}_X-Regular\.woff') {
    throw 'QCF page fonts are still present in the local package or its asset manifest. They must remain downloadable, not bundled in the APK.'
}

if (-not (Test-Path $packageSource) -or -not (Test-Path $pageViewSource) -or -not (Test-Path $pageRendererSource)) {
    throw 'The local qcf_quran package is incomplete; expected source files were not found.'
}

$sourceText = Get-Content -LiteralPath $packageSource -Raw -Encoding UTF8
if ($sourceText -match '_qooutVerseIndex') {
    throw 'Unexpected state: local qcf_quran was not reset to the pristine hosted source.'
}

$indexBlock = @'
/// Qoout performance index: keeps all public qcf_quran methods/signatures intact.
int _qooutVerseKey(int surahNumber, int verseNumber) =>
    surahNumber * 1000 + verseNumber;

late final Map<int, dynamic> _qooutVerseIndex = <int, dynamic>{
  for (final row in quranText)
    _qooutVerseKey(
      (row['surah_number'] as num).toInt(),
      (row['verse_number'] as num).toInt(),
    ): row,
};

late final Map<int, int> _qooutPageIndex = <int, int>{
  for (var pageIndex = 0; pageIndex < pageData.length; pageIndex++)
    for (final range in pageData[pageIndex])
      for (
        var ayah = (range['start'] as num).toInt();
        ayah <= (range['end'] as num).toInt();
        ayah++
      )
        _qooutVerseKey((range['surah'] as num).toInt(), ayah): pageIndex + 1,
};

'@

$insertPattern = '(?m)^List getPageData\(int pageNumber\) \{'
if (-not [regex]::IsMatch($sourceText, $insertPattern)) {
    throw 'Could not find the qcf_quran insertion point for indexed lookups.'
}
$sourceText = [regex]::Replace(
    $sourceText,
    $insertPattern,
    [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $indexBlock + $m.Value },
    1
)

$newPageNumber = @'
int getPageNumber(int surahNumber, int verseNumber) {
  if (surahNumber > 114 || surahNumber <= 0) {
    throw "No Surah found with given surahNumber";
  }
  final page = _qooutPageIndex[_qooutVerseKey(surahNumber, verseNumber)];
  if (page == null) throw "Invalid verse number.";
  return page;
}
'@
$newVerse = @'
String getVerse(
  int surahNumber,
  int verseNumber, {
  bool verseEndSymbol = false,
}) {
  final row = _qooutVerseIndex[_qooutVerseKey(surahNumber, verseNumber)];
  final verse = row == null ? '' : (row['content']?.toString() ?? '');
  if (verse.isEmpty) {
    throw "No verse found with given surahNumber and verseNumber.\n\n";
  }
  return verse + (verseEndSymbol ? getVerseEndSymbol(verseNumber) : "");
}
'@
$newVerseQcf = @'
String getVerseQCF(
  int surahNumber,
  int verseNumber, {
  bool verseEndSymbol = true,
}) {
  final row = _qooutVerseIndex[_qooutVerseKey(surahNumber, verseNumber)];
  final qcfData = row == null ? '' : (row['qcfData']?.toString() ?? '');
  if (qcfData.isEmpty) {
    throw "No verse found with given surahNumber and verseNumber.\n\n";
  }
  if (verseEndSymbol) return qcfData;
  final endsWithNewline = qcfData.endsWith('\n');
  return qcfData.substring(
    0,
    qcfData.length - (endsWithNewline ? 2 : 1),
  );
}
'@
$newVerseNumberQcf = @'
String getVerseNumberQCF(
  int surahNumber,
  int verseNumber, {
  bool verseEndSymbol = true,
}) {
  final row = _qooutVerseIndex[_qooutVerseKey(surahNumber, verseNumber)];
  final qcfData = row == null ? '' : (row['qcfData']?.toString() ?? '');
  if (qcfData.isEmpty) {
    throw "No verse found with given surahNumber and verseNumber.\n\n";
  }
  final endsWithNewline = qcfData.endsWith('\n');
  return endsWithNewline
      ? qcfData.substring(qcfData.length - 2, qcfData.length - 1)
      : qcfData.substring(qcfData.length - 1);
}
'@

$sourceText = Replace-DartFunction -Source $sourceText -FunctionName 'getPageNumber' -Replacement $newPageNumber
$sourceText = Replace-DartFunction -Source $sourceText -FunctionName 'getVerse' -Replacement $newVerse
$sourceText = Replace-DartFunction -Source $sourceText -FunctionName 'getVerseQCF' -Replacement $newVerseQcf
$sourceText = Replace-DartFunction -Source $sourceText -FunctionName 'getVerseNumberQCF' -Replacement $newVerseNumberQcf

if ($sourceText -notmatch 'late final Map<int, dynamic> _qooutVerseIndex' -or
    ([regex]::Matches($sourceText, '_qooutVerseIndex\[_qooutVerseKey')).Count -lt 3 -or
    $sourceText -notmatch '_qooutPageIndex\[_qooutVerseKey') {
    throw 'QCF indexed-lookup patch could not be verified.'
}
Write-Utf8NoBom $packageSource $sourceText

# Cache one adjacent viewport so the next page's RichText layout and QCF font
# are prepared before the finger reaches it. Start drag tracking at pointer-down
# and retain page snapping for predictable one-page turns.
$pageSourceText = Get-Content -LiteralPath $pageViewSource -Raw -Encoding UTF8
# DragStartBehavior is declared in Flutter's gestures library, not material.dart.
# Add the import to the freshly copied upstream source before using it below.
if ($pageSourceText -notmatch "(?m)^import 'package:flutter/gestures\.dart';\s*$") {
    $withGesturesImport = [regex]::Replace(
        $pageSourceText,
        "(?m)^import 'package:flutter/material\.dart';\s*$",
        "import 'package:flutter/gestures.dart';`r`nimport 'package:flutter/material.dart';",
        1
    )
    if ($withGesturesImport -eq $pageSourceText) {
        throw 'Could not add the Flutter gestures import required by DragStartBehavior.'
    }
    $pageSourceText = $withGesturesImport
}
if ($pageSourceText -notmatch "(?m)^import 'package:flutter/gestures\.dart';\s*$") {
    throw 'Flutter gestures import was not added to quran_pageview.dart.'
}
if ($pageSourceText -notmatch 'allowImplicitScrolling:\s*true') {
    $pageSourceText = [regex]::Replace(
        $pageSourceText,
        '(?m)^(\s*)controller: _controller,\s*$',
        '$1controller: _controller,' + "`r`n" + '$1allowImplicitScrolling: true,' + "`r`n" + '$1dragStartBehavior: DragStartBehavior.down,' + "`r`n" + '$1pageSnapping: true,',
        1
    )
    if ($pageSourceText -notmatch 'allowImplicitScrolling:\s*true' -or
        $pageSourceText -notmatch 'dragStartBehavior:\s*DragStartBehavior\.down' -or
        $pageSourceText -notmatch 'pageSnapping:\s*true') {
        throw 'Could not apply the lightweight swipe configuration in PageviewQuran.'
    }
    Write-Utf8NoBom $pageViewSource $pageSourceText
}

# Upstream already passes widget.physics into PageView.builder. Keep that
# single argument; Qoout supplies its physics through the public constructor.
$pageSourceText = Get-Content -LiteralPath $pageViewSource -Raw -Encoding UTF8
if ([regex]::Matches($pageSourceText, '(?m)^\s*physics:\s*widget\.physics,\s*$').Count -ne 1) {
    throw 'Expected exactly one upstream PageView physics argument.'
}

# Vertical Mushaf browsing: PageviewQuran has no axis parameter, so expose a
# tiny static switch (QooutMushafScroll.axis) that Qoout sets before building
# the pager, and feed it to the single upstream PageView.builder call.
$pageSourceText = Get-Content -LiteralPath $pageViewSource -Raw -Encoding UTF8
if ($pageSourceText -notmatch 'QooutMushafScroll') {
    $pageSourceText = [regex]::Replace(
        $pageSourceText,
        '(?m)^(\s*)physics:\s*widget\.physics,\s*$',
        '$1physics: widget.physics,' + "`r`n" + '$1scrollDirection: QooutMushafScroll.axis,',
        1
    )
    $pageSourceText = $pageSourceText.TrimEnd() + "`r`n`r`n" +
        "/// Qoout: scroll axis used by PageviewQuran (set before building the pager).`r`n" +
        "class QooutMushafScroll {`r`n" +
        "  static Axis axis = Axis.horizontal;`r`n" +
        "}`r`n"
    if ($pageSourceText -notmatch 'scrollDirection:\s*QooutMushafScroll\.axis') {
        throw 'Could not apply the vertical scroll direction to PageviewQuran.'
    }
    Write-Utf8NoBom $pageViewSource $pageSourceText
}

# Landscape wraps each pager item in its own vertical reading viewport.
$pageSourceText = Get-Content -LiteralPath $pageViewSource -Raw -Encoding UTF8
$itemPattern = '(?s)return QcfPage\((.*?)(\r?\n[ \t]*\);)(?=\s*\},)'
if ([regex]::Matches($pageSourceText, $itemPattern).Count -ne 1 -or
    -not $pageSourceText.Contains('const PageviewQuran({') -or
    -not $pageSourceText.Contains('this.initialPageNumber = 1,')) {
    throw 'Could not locate the QCF pager item and constructor for the page wrapper.'
}
$constructorWithWrapper = @'
final Widget Function(int page, Widget child)? pageWrapper;

  const PageviewQuran({
'@
$pageSourceText = $pageSourceText.Replace('const PageviewQuran({', $constructorWithWrapper.TrimEnd())
$initialPageWithWrapper = @'
this.initialPageNumber = 1,
    this.pageWrapper,
'@
$pageSourceText = $pageSourceText.Replace('this.initialPageNumber = 1,', $initialPageWithWrapper.TrimEnd())
$itemReplacement = @'
final page = QcfPage($1$2
            return widget.pageWrapper?.call(pageNumber, page) ?? page;
'@
$pageSourceText = [regex]::Replace($pageSourceText, $itemPattern, $itemReplacement.TrimEnd())
Write-Utf8NoBom $pageViewSource $pageSourceText

# Remove the nested vertical scrolling widgets from each QCF page. The old
# Scrollbar -> SingleChildScrollView -> shrink-wrapped ListView stack installed
# multiple vertical drag recognizers inside the horizontal PageView. That made
# finger swipes compete in the gesture arena and could stall page-following,
# even though direct page jumps were fast. The page scroll containers are
# removed; the verse-rendering strategy is replaced below with Skoon's approach.
$rendererText = Get-Content -LiteralPath $pageRendererSource -Raw -Encoding UTF8
$mediaPattern = '(?m)^\s*final screenSize = MediaQuery\.of\(context\)\.size;\r?\n\s*final isPortrait =\s*\r?\n\s*MediaQuery\.of\(context\)\.orientation == Orientation\.portrait;'
$mediaReplacement = @'
    final screenSize = MediaQuery.of(context).size;
    final isPortrait =
        MediaQuery.of(context).orientation == Orientation.portrait;
    // Header and footer space is reserved by Qoout outside the page renderer.
    const qooutTopClearance = 0.0;
'@
$rendererTextWithClearance = [regex]::Replace($rendererText, $mediaPattern, $mediaReplacement, 1)
if ($rendererTextWithClearance -eq $rendererText) {
    throw 'Could not install the reserved Quran page regions.'
}
$rendererText = $rendererTextWithClearance
if ($rendererText -match 'Scrollbar\s*\(\s*child:\s*SingleChildScrollView') {
    $layoutStart = $rendererText.IndexOf('    return Stack(', [System.StringComparison]::Ordinal)
    if ($layoutStart -lt 0) {
        throw 'Could not locate the QCF page layout to remove nested scroll views.'
    }
    $methodEndMatch = [regex]::Match($rendererText.Substring($layoutStart), '\r?\n  }\r?\n}')
    if (-not $methodEndMatch.Success) {
        throw 'Could not locate the end of QcfPage.build while optimizing swipe gestures.'
    }
    $methodEnd = $layoutStart + $methodEndMatch.Index
    $layoutEnd = $rendererText.LastIndexOf('    );', $methodEnd, [System.StringComparison]::Ordinal)
    if ($layoutEnd -lt $layoutStart) {
        throw 'Could not locate the QCF page layout closing expression.'
    }
    $layoutEnd += '    );'.Length
    $newLayout = @'
    // Widen the stamp without reflowing words or changing line height.
    // The virtual Quran canvas already accounts for the app window.
    final qooutAvailableWidth = screenSize.width.clamp(1.0, double.infinity);
    final qooutTextWidthScale = 1.0 + 14.0 / qooutAvailableWidth;
    final qooutLineHeight = baseFontSize * ((pageNumber == 1 || pageNumber == 2)
        ? 2.2 * h : theme.verseHeight * h);
    return RepaintBoundary(
      child: SizedBox(height: screenSize.height, width: screenSize.width,
        child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topCenter,
          child: QooutQuranPageMeasure(page: pageNumber, lineHeight: qooutLineHeight,
            child: SizedBox(width: screenSize.width,
              child: Padding(padding: EdgeInsets.only(top: qooutTopClearance),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.diagonal3Values(qooutTextWidthScale, 1.0, 1.0),
                  child: Text.rich(TextSpan(children: verseSpans),
                  locale: const Locale("ar"), textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontFamily: pageFont, package: 'qcf_quran',
                    fontSize: isPortrait ? baseFontSize : (pageNumber == 1 || pageNumber == 2) ? 20 * sp : baseFontSize - (17 * sp),
                    color: theme.verseTextColor,
                    height: isPortrait ? (pageNumber == 1 || pageNumber == 2) ? 2.2 * h : theme.verseHeight * h : 4 * h,
                    letterSpacing: theme.letterSpacing, wordSpacing: theme.wordSpacing,
                  ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
'@
    $rendererText = $rendererText.Substring(0, $layoutStart) + $newLayout + $rendererText.Substring($layoutEnd)
    Write-Utf8NoBom $pageRendererSource $rendererText
}

# Copy Skoon's actual QCF rendering strategy, not just its spacing tweak.
# Skoon renders each ayah's complete qcfData as one contiguous run. In qcf_quran,
# verseEndSymbol:true returns that same complete qcfData (ayah-end glyph and
# any stored line break included). The previous patch incorrectly used
# verseEndSymbol:false and then appended the marker as a separate child span;
# that is not the way Skoon does it and can change where the next ayah wraps.
# Skoon also strips ordinary U+0020 spaces and inserts U+200A only at the
# beginning of EACH page/surah range (v == start), not just ranges[0].
$verseLogicMarker = '        // Verse Number Logic'
$verseLogicMatches = [regex]::Matches($rendererText, [regex]::Escape($verseLogicMarker))
if ($verseLogicMatches.Count -eq 1) {
    $verseLogicIndex = $verseLogicMatches[0].Index
} else {
    # Compatible fallback for package revisions which remove this comment.
    $fallbackMarker = [regex]::Match($rendererText, '(?m)^\s*final verseBgColor\s*=')
    if (-not $fallbackMarker.Success) {
        throw "Could not locate the QCF per-verse rendering section (comment matches: $($verseLogicMatches.Count))."
    }
    $fallbackLineEnd = $rendererText.IndexOf("`n", $fallbackMarker.Index)
    if ($fallbackLineEnd -lt 0) { throw 'Could not locate the end of final verseBgColor declaration.' }
    $verseLogicIndex = $fallbackLineEnd + 1
}
$verseAddPattern = 'verseSpans\s*\.\s*add\s*\('
$verseAddMatches = [regex]::Matches($rendererText.Substring($verseLogicIndex), $verseAddPattern)
if ($verseAddMatches.Count -ne 1) {
    throw "Expected one verseSpans.add call after the verse-number section; found $($verseAddMatches.Count)."
}
$verseAddIndex = $verseLogicIndex + $verseAddMatches[0].Index

# Find the matching closing parenthesis while ignoring Dart strings/comments.
# This avoids relying on whitespace/indentation in the upstream package source.
$openParenIndex = $rendererText.IndexOf('(', $verseAddIndex)
if ($openParenIndex -lt 0) {
    throw 'Could not locate the opening parenthesis of verseSpans.add(...).'
}
$parenDepth = 0
$dartState = 'code'
$dartQuote = [char]0
$dartTriple = $false
$callEndIndex = -1
for ($i = $openParenIndex; $i -lt $rendererText.Length; $i++) {
    $ch = $rendererText[$i]
    $next = if ($i + 1 -lt $rendererText.Length) { $rendererText[$i + 1] } else { [char]0 }
    $next2 = if ($i + 2 -lt $rendererText.Length) { $rendererText[$i + 2] } else { [char]0 }

    if ($dartState -eq 'lineComment') {
        if ($ch -eq "`n") { $dartState = 'code' }
        continue
    }
    if ($dartState -eq 'blockComment') {
        if ($ch -eq '*' -and $next -eq '/') { $dartState = 'code'; $i++ }
        continue
    }
    if ($dartState -eq 'singleString' -or $dartState -eq 'doubleString') {
        if ($ch -eq '\') { $i++; continue }
        if ($dartTriple) {
            if ($ch -eq $dartQuote -and $next -eq $dartQuote -and $next2 -eq $dartQuote) {
                $dartState = 'code'; $i += 2; $dartTriple = $false
            }
        } elseif ($ch -eq $dartQuote) {
            $dartState = 'code'
        }
        continue
    }

    if ($ch -eq '/' -and $next -eq '/') { $dartState = 'lineComment'; $i++; continue }
    if ($ch -eq '/' -and $next -eq '*') { $dartState = 'blockComment'; $i++; continue }
    if ($ch -eq "'") {
        $dartQuote = "'"
        $dartTriple = ($next -eq "'" -and $next2 -eq "'")
        $dartState = 'singleString'
        if ($dartTriple) { $i += 2 }
        continue
    }
    if ($ch -eq '"') {
        $dartQuote = '"'
        $dartTriple = ($next -eq '"' -and $next2 -eq '"')
        $dartState = 'doubleString'
        if ($dartTriple) { $i += 2 }
        continue
    }
    if ($ch -eq '(') { $parenDepth++ }
    elseif ($ch -eq ')') {
        $parenDepth--
        if ($parenDepth -eq 0) { $callEndIndex = $i; break }
    }
}
if ($callEndIndex -lt 0) {
    throw 'Could not find the matching close parenthesis for verseSpans.add(...).'
}
$statementEndIndex = $callEndIndex + 1
while ($statementEndIndex -lt $rendererText.Length -and
       [char]::IsWhiteSpace($rendererText[$statementEndIndex]) -and
       $rendererText[$statementEndIndex] -ne "`n") {
    $statementEndIndex++
}
if ($statementEndIndex -lt $rendererText.Length -and $rendererText[$statementEndIndex] -eq ';') {
    $statementEndIndex++
}
if ($statementEndIndex -lt $rendererText.Length -and $rendererText[$statementEndIndex] -eq "`r") { $statementEndIndex++ }
if ($statementEndIndex -lt $rendererText.Length -and $rendererText[$statementEndIndex] -eq "`n") { $statementEndIndex++ }

$skoonVerseRenderer = @'
        // Skoon-compatible text composition: the complete QCF ayah data (body,
        // end glyph and any stored line break) is emitted in ONE contiguous
        // run, with ordinary spaces stripped and U+200A at range starts.
        // The run is split only at the ayah-end glyph so the marker can carry
        // its own colour; no characters are added, removed or reordered.
        final rawQcfVerse = getVerseQCF(
          surah,
          v,
          verseEndSymbol: true,
        );
        String qcfVerseText = rawQcfVerse.replaceAll(' ', '');

        if (v == start && qcfVerseText.length > 1) {
          qcfVerseText =
              "${qcfVerseText.substring(0, 1)}\u200A${qcfVerseText.substring(1)}";
        }

        final qooutVerseStyle = verseBgColor != null
            ? TextStyle(backgroundColor: verseBgColor)
            : null;
        final qooutHasTrailingNewline = qcfVerseText.endsWith('\n');
        final qooutMarkerStart =
            qcfVerseText.length - (qooutHasTrailingNewline ? 2 : 1);
        if (qooutMarkerStart > 0) {
          final body = qcfVerseText.substring(0, qooutMarkerStart);
          final paper = theme.pageBackgroundColor == const Color(0xFFEBD8BF);
          final highlights = paper
              ? _qooutDivineNameRanges(
                  qoout_qcf.getVerse(surah, v),
                  rawQcfVerse.substring(0, rawQcfVerse.length -
                      (qooutHasTrailingNewline ? 2 : 1)),
                  v == start && qcfVerseText.length > 1,
                )
              : const <({int start, int end})>[];
          var offset = 0;
          for (final match in highlights) {
            if (match.start > offset) {
              verseSpans.add(TextSpan(
                text: body.substring(offset, match.start),
                recognizer: recognizer,
                style: qooutVerseStyle,
              ));
            }
            verseSpans.add(TextSpan(
              text: body.substring(match.start, match.end),
              recognizer: recognizer,
              style: (qooutVerseStyle ?? const TextStyle())
                  .copyWith(color: const Color(0xFFB71C1C)),
            ));
            offset = match.end;
          }
          if (offset < body.length) {
            verseSpans.add(TextSpan(
              text: body.substring(offset),
              recognizer: recognizer,
              style: qooutVerseStyle,
            ));
          }
          verseSpans.add(
            TextSpan(
              text: qcfVerseText.substring(qooutMarkerStart),
              recognizer: recognizer,
              style: (qooutVerseStyle ?? const TextStyle())
                  .copyWith(color: theme.verseNumberColor),
            ),
          );
        } else {
          verseSpans.add(
            TextSpan(
              text: qcfVerseText,
              recognizer: recognizer,
              style: qooutVerseStyle,
            ),
          );
        }
'@
$rendererText = $rendererText.Substring(0, $verseLogicIndex) +
    $skoonVerseRenderer + $rendererText.Substring($statementEndIndex)

# Keep the complete QCF verse, the existing range spacing and a separately
# coloured verse marker when constructing the renderer.
if ($rendererText -notmatch 'getVerseQCF\(\s*surah,\s*v,\s*verseEndSymbol:\s*true' -or
    $rendererText -notmatch "replaceAll\(' ', ''\)" -or
    $rendererText -notmatch 'v\s*==\s*start' -or
    $rendererText -notmatch '\\u200A' -or
    $rendererText -notmatch 'color:\s*theme\.verseNumberColor' -or
    $rendererText -match 'verseNumberSpan') {
    throw 'The Skoon-compatible QCF renderer (with coloured ayah marker) could not be verified.'
}
$pageMetricsCode = @'

final _qooutWordPattern = RegExp(r'[^\s\u200A]+');
final _qooutGlyphPattern = RegExp(r'[^\s\u200A]', unicode: true);
final _qooutNonArabicLetter = RegExp(r'[^\u0621-\u063A\u0641-\u064A\u0671]');
final _qooutDivineName = RegExp(r'^(?:[وف]?(?:ب?الله|لله))$');

/// Use the ayah's Arabic text to identify words, then colour the corresponding
/// QCF glyphs without replacing the page-font text or changing its spacing.
List<({int start, int end})> _qooutDivineNameRanges(
  String verse,
  String glyphs,
  bool hasInitialHairSpace,
) {
  final words = _qooutWordPattern.allMatches(verse).map((match) =>
    match.group(0)!.replaceAll('ﷲ', 'الله')
        .replaceAll(_qooutNonArabicLetter, '').replaceAll('ٱ', 'ا'))
      .where((word) => word.isNotEmpty).toList();
  final indexes = <int>[
    for (var i = 0; i < words.length; i++)
      if (_qooutDivineName.hasMatch(words[i])) i,
  ];
  if (indexes.isEmpty) return const [];

  var runs = _qooutWordPattern.allMatches(glyphs).toList();
  if (runs.length != words.length) {
    runs = _qooutGlyphPattern.allMatches(glyphs).toList();
  }
  // Never guess when the two sources disagree on the word count.
  if (runs.length != words.length) return const [];
  int offset(int index, {required bool isEnd}) {
    final length = glyphs.substring(0, index).replaceAll(' ', '').length;
    // The inserted space can sit inside or immediately after the first glyph.
    return length + (hasInitialHairSpace && (isEnd ? length > 1 : length >= 1) ? 1 : 0);
  }
  return [
    for (final i in indexes)
      (start: offset(runs[i].start, isEnd: false),
       end: offset(runs[i].end, isEnd: true)),
  ];
}


/// Intrinsic page height, measured before the outer viewport's zoom transform.
class QooutQuranPageMetrics extends Notification {
  final int page;
  final double height, lineHeight, layoutHeight;
  const QooutQuranPageMetrics(this.page, this.height, this.lineHeight, this.layoutHeight);
}
class QooutPageMeasurementScope extends InheritedWidget {
  final bool enabled;
  const QooutPageMeasurementScope({super.key, required this.enabled, required super.child});
  @override
  bool updateShouldNotify(QooutPageMeasurementScope oldWidget) => oldWidget.enabled != enabled;
}
class QooutQuranPageMeasure extends StatefulWidget {
  final int page;
  final double lineHeight;
  final Widget child;
  const QooutQuranPageMeasure({super.key, required this.page,
    required this.lineHeight, required this.child});
  @override
  State<QooutQuranPageMeasure> createState() => _QooutQuranPageMeasureState();
}
class _QooutQuranPageMeasureState extends State<QooutQuranPageMeasure> {
  final _key = GlobalKey();
  bool _pending = false;
  Widget _measuredChild() {
    final scope = context.dependOnInheritedWidgetOfExactType<QooutPageMeasurementScope>();
    if (scope?.enabled == true && !_pending) {
      _pending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pending = false;
        if (!mounted) return;
        final box = _key.currentContext?.findRenderObject();
        if (box is RenderBox && box.hasSize && box.size.height.isFinite) {
          var contentHeight = box.size.height;
          RenderParagraph? paragraph;
          void findParagraph(RenderObject object) {
            if (paragraph != null) return;
            if (object is RenderParagraph) { paragraph = object; return; }
            object.visitChildren(findParagraph);
          }
          findParagraph(box);
          final text = paragraph?.text.toPlainText().trimRight() ?? '';
          if (paragraph != null && text.isNotEmpty) {
            final boxes = paragraph!.getBoxesForSelection(
              TextSelection(baseOffset: text.length - 1, extentOffset: text.length),
              boxHeightStyle: qoout_ui.BoxHeightStyle.max);
            if (boxes.isNotEmpty) {
              final origin = paragraph!.localToGlobal(Offset.zero, ancestor: box);
              contentHeight = origin.dy + boxes.last.bottom;
            }
          }
          QooutQuranPageMetrics(widget.page, contentHeight, widget.lineHeight,
            box.size.height).dispatch(context);
        }
      });
    }
    return SizedBox(key: _key, child: widget.child);
  }
  @override
  Widget build(BuildContext context) => _measuredChild();
}
'@
$rendererText = "import 'package:qcf_quran/qcf_quran.dart' as qoout_qcf;`r`nimport 'package:flutter/rendering.dart';`r`nimport 'dart:ui' as qoout_ui;`r`n" + $rendererText + $pageMetricsCode
Write-Utf8NoBom $pageRendererSource $rendererText

# TextSpan does not own/dispose GestureRecognizers. The upstream QcfPage
# allocated a LongPressGestureRecognizer per verse without disposing it. Give
# each page State explicit ownership so recognizers are released on rebuild and
# when the page leaves the PageView.
if ($rendererText -notmatch 'class QcfPage extends StatefulWidget') {
    $rendererText = [regex]::Replace(
        $rendererText,
        'class QcfPage extends StatelessWidget',
        'class QcfPage extends StatefulWidget',
        1
    )
    if ($rendererText -notmatch 'class QcfPage extends StatefulWidget') {
        throw 'Could not convert QcfPage to StatefulWidget for gesture lifecycle management.'
    }
}
$stateBuildPattern = '(?m)^  @override\r?\n  Widget build\(BuildContext context\) \{'
$stateBuildReplacement = @'
  @override
  State<QcfPage> createState() => _QcfPageState();
}

class _QcfPageState extends State<QcfPage> {
  final Set<GestureRecognizer> _qooutGestureRecognizers = <GestureRecognizer>{};
  final Map<String, LongPressGestureRecognizer> _qooutPressCache = {};
  LongPressGestureRecognizer _qooutPress(int surah, int verse) =>
      _qooutPressCache.putIfAbsent('$surah:$verse', () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 600)));

  int get pageNumber => widget.pageNumber;
  QcfThemeData get theme => widget.theme;
  double? get fontSize => widget.fontSize;
  double get sp => widget.sp;
  double get h => widget.h;
  void Function(int, int)? get onLongPress => widget.onLongPress;
  void Function(int, int)? get onLongPressUp => widget.onLongPressUp;
  void Function(int, int)? get onLongPressCancel => widget.onLongPressCancel;
  void Function(int, int, LongPressStartDetails)? get onLongPressDown => widget.onLongPressDown;
  void Function(int, int)? get onTap => widget.onTap;
  Color? Function(int, int)? get verseBackgroundColor => widget.verseBackgroundColor;

  void _disposeQcfGestureRecognizers() {
    for (final recognizer in _qooutGestureRecognizers) {
      recognizer.dispose();
    }
    _qooutGestureRecognizers.clear();
    _qooutPressCache.clear();
  }

  @override
  void dispose() {
    _disposeQcfGestureRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
'@
$stateBuildCount = [regex]::Matches($rendererText, $stateBuildPattern).Count
if ($stateBuildCount -ne 1) {
    throw "Expected exactly one QcfPage build method to convert; found $stateBuildCount."
}
$rendererText = [regex]::Replace($rendererText, $stateBuildPattern, $stateBuildReplacement, 1)
# Reuse the same per-ayah recognizer when transient selection changes theme.
# Recreating/disposal during pointer-down would cancel the long-press itself.
if ($rendererText -notmatch 'LongPressGestureRecognizer\(\)') {
    throw 'Could not locate the QCF long-press recognizer factory.'
}
$rendererText = $rendererText.Replace('LongPressGestureRecognizer()', '_qooutPress(surah, v)')
# Restore the cache factory itself (it has no surah/v scope outside its method).
$rendererText = $rendererText.Replace("() => _qooutPress(surah, v)", "() => LongPressGestureRecognizer(duration: const Duration(milliseconds: 600))")
$recognizerMarker = '(?m)^        final verseBgColor ='
if (-not [regex]::IsMatch($rendererText, $recognizerMarker)) {
    throw 'Could not find the per-verse recognizer registration point.'
}
$rendererText = [regex]::Replace(
    $rendererText,
    $recognizerMarker,
    @'
        if (recognizer != null) _qooutGestureRecognizers.add(recognizer);
        if (recognizer is LongPressGestureRecognizer) {
          recognizer.onLongPressDown = (details) => onLongPressDown?.call(surah, v,
            LongPressStartDetails(globalPosition: details.globalPosition, localPosition: details.localPosition));
        }
        final verseBgColor =
'@,
    1
)
if ($rendererText -notmatch 'class _QcfPageState extends State<QcfPage>' -or
    $rendererText -notmatch '_disposeQcfGestureRecognizers\(\)' -or
    $rendererText -notmatch '_qooutGestureRecognizers\.add\(recognizer\)') {
    throw 'QCF recognizer lifecycle patch could not be verified.'
}
Write-Utf8NoBom $pageRendererSource $rendererText

if ($rendererText -match 'Scrollbar\s*\(\s*child:\s*SingleChildScrollView') {
    throw 'Nested QCF page scrollables were not removed; swipe optimization verification failed.'
}
if ($rendererText -notmatch 'qooutTopClearance' -or
    $rendererText -notmatch 'EdgeInsets\.only\(top:\s*qooutTopClearance\)' -or
    $rendererText -notmatch 'class _QcfPageState extends State<QcfPage>') {
    throw 'The QCF page layout/lifecycle optimizations are incomplete.'
}
if ($rendererText -notmatch 'v\s*==\s*start' -or
    $rendererText -notmatch "replaceAll\(' ', ''\)" -or
    $rendererText -notmatch '\\u200A') {
    throw 'The Skoon-style QCF verse spacing patch is missing from the final renderer.'
}


# Register QCF page fonts at runtime from the downloaded on-device font directory.
$dynamicFontsPath = Join-Path $packageRoot 'lib\src\qcf_dynamic_fonts.dart'
$dynamicFontsSource = @'
/// App-provided loader for page-specific QCF fonts.
class QcfDynamicFonts {
  static Future<void> Function(int page)? ensurePageLoaded;
  static bool Function(int page)? pageReady;
}
'@
Write-Utf8NoBom $dynamicFontsPath $dynamicFontsSource
$qcfLibraryPath = Join-Path $packageRoot 'lib\qcf_quran.dart'
$qcfLibraryText = Get-Content -LiteralPath $qcfLibraryPath -Raw -Encoding UTF8
if ($qcfLibraryText -notmatch "qcf_dynamic_fonts.dart") {
    $qcfLibraryText = $qcfLibraryText.Replace("export 'src/qcf_page.dart';", "export 'src/qcf_page.dart';`r`nexport 'src/qcf_dynamic_fonts.dart';")
}
Write-Utf8NoBom $qcfLibraryPath $qcfLibraryText
$qcfRendererText = Get-Content -LiteralPath $pageRendererSource -Raw -Encoding UTF8
if ($qcfRendererText -notmatch 'QcfDynamicFonts.ensurePageLoaded') {
    $qcfRendererText = $qcfRendererText.Replace(
        "import 'package:qcf_quran/src/header_widget.dart';",
        "import 'package:qcf_quran/src/header_widget.dart';`r`nimport 'package:qcf_quran/src/qcf_dynamic_fonts.dart';"
    )
    $statePattern = 'class _QcfPageState extends State<QcfPage>\s*\{'
    $stateReplacement = @'
class _QcfPageState extends State<QcfPage> {
  Future<void>? _qooutFontLoadFuture;
  int? _qooutFontLoadPage;
  bool? _qooutFontLoadIncludesBasmala;
'@
    $qcfRendererText = [regex]::Replace($qcfRendererText, $statePattern, $stateReplacement, 1)
    if ($qcfRendererText -notmatch '_qooutFontLoadIncludesBasmala') {
        throw 'Could not add the stable QCF page-font future cache.'
    }
    $buildPattern = '(?s)  @override\s+Widget build\(BuildContext context\) \{\s+// Validate page number'
    $buildReplacement = @'
  Future<void>? _ensureQcfFonts() {
    final ensureFont = QcfDynamicFonts.ensurePageLoaded;
    if (ensureFont == null) return null;
    final includesBasmala = theme.showBasmala && pageNumber != 1 && pageNumber != 187;
    final ready = QcfDynamicFonts.pageReady;
    if (ready != null && ready(pageNumber) && (!includesBasmala || ready(1))) return null;
    if (_qooutFontLoadFuture != null &&
        _qooutFontLoadPage == pageNumber &&
        _qooutFontLoadIncludesBasmala == includesBasmala) {
      return _qooutFontLoadFuture;
    }
    _qooutFontLoadPage = pageNumber;
    _qooutFontLoadIncludesBasmala = includesBasmala;
    final fontsToLoad = <Future<void>>[ensureFont(pageNumber)];
    if (includesBasmala) fontsToLoad.add(ensureFont(1));
    return _qooutFontLoadFuture = () async {
      await Future.wait<void>(fontsToLoad);
    }();
  }

  @override
  void didUpdateWidget(covariant QcfPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageNumber != widget.pageNumber ||
        oldWidget.theme.showBasmala != theme.showBasmala) {
      _qooutFontLoadFuture = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fontLoadFuture = _ensureQcfFonts();
    if (fontLoadFuture == null) return _buildPage(context);
    return FutureBuilder<void>(
      future: fontLoadFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text('تعذر تحميل خط صفحة المصحف'));
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        return _buildPage(context);
      },
    );
  }

  Widget _buildPage(BuildContext context) {
    // Validate page number
'@
    $qcfRendererText = [regex]::Replace($qcfRendererText, $buildPattern, $buildReplacement, 1)
    if ($qcfRendererText -notmatch 'QcfDynamicFonts.ensurePageLoaded') {
        throw 'Could not add the on-demand QCF page font loader.'
    }
}
# The dynamically registered font family has no package namespace.
$qcfRendererText = $qcfRendererText.Replace("package: 'qcf_quran',", '')
Write-Utf8NoBom $pageRendererSource $qcfRendererText

# Switch the application to the freshly patched local package.
$pubspecText = Get-Content -LiteralPath $pubspecPath -Raw -Encoding UTF8
if ($pubspecText -notmatch '(?m)^  qcf_quran:\s*\r?\n\s+path:\s+packages/qcf_quran\s*$') {
    $updated = [regex]::Replace(
        $pubspecText,
        '(?m)^  qcf_quran:\s*\^0\.0\.5\s*$',
        "  qcf_quran:`r`n    path: packages/qcf_quran",
        1
    )
    if ($updated -eq $pubspecText) {
        throw 'Could not update the qcf_quran dependency in pubspec.yaml.'
    }
    Write-Utf8NoBom $pubspecPath $updated
}

Write-Host 'QCF performance patch is ready.' -ForegroundColor Green
Write-Host 'Indexed lookups, separate header/text/footer regions, Skoon-compatible full-QCF single-span rendering, managed ayah recognizers, pointer-based tap handling, and one-viewport neighbor caching are enabled.' -ForegroundColor DarkGray
Write-Host 'Preparing the local package dependency...' -ForegroundColor Cyan
& $flutterExecutable pub get
if ($LASTEXITCODE -ne 0) { throw "flutter pub get after QCF patch failed ($LASTEXITCODE)." }
