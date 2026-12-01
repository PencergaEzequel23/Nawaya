

@echo off
setlocal
title Nawaya Journey Image Updater
set "NW_UPDATER=%~f0"
set "NW_PROJECT=%~dp0"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $text=[IO.File]::ReadAllText($env:NW_UPDATER); $marker='# NAWAYA_'+'POWERSHELL_START'; $position=$text.LastIndexOf($marker); if($position -lt 0){throw 'Updater is incomplete.'}; & ([scriptblock]::Create($text.Substring($position+$marker.Length))) } catch { Write-Host ('Update failed: '+$_.Exception.Message) -ForegroundColor Red; exit 1 }"

set "NW_RESULT=%ERRORLEVEL%"
echo.
pause
exit /b %NW_RESULT%

# NAWAYA_POWERSHELL_START

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root = $env:NW_PROJECT
$htmlPath = Join-Path $root 'our-story.html'

if (!(Test-Path -LiteralPath $htmlPath -PathType Leaf)) {
    throw 'Put this BAT beside our-story.html in your local Nawaya folder.'
}

$utf8 = New-Object System.Text.UTF8Encoding($false, $true)
$html = [IO.File]::ReadAllText($htmlPath, $utf8)

$sectionPattern = '(?is)<section\b(?=[^>]*\bclass\s*=\s*["''](?:[^"'']*\s)?journey(?:\s[^"'']*)?["''])[^>]*>.*?</section\s*>'
$sections = [regex]::Matches($html, $sectionPattern)

if ($sections.Count -ne 1) {
    throw 'Expected one journey section. Your page was not changed.'
}

$section = $sections[0]
$images = [regex]::Matches($section.Value, '(?is)<img\b[^>]*>')

if ($images.Count -ne 3) {
    throw 'Expected exactly three journey images. Your page was not changed.'
}

$names = @(
    'first-store.png',
    'first-branch.png',
    'philippines-map.png'
)

$urls = @(
    'https://www.figma.com/api/mcp/asset/52dbba98-0a97-4cd8-a94f-126e99c5fbe0.png',
    'https://www.figma.com/api/mcp/asset/bf61c2d1-66e9-4bc4-9861-7ea5f2882b60.png',
    'https://www.figma.com/api/mcp/asset/138ce03b-42e1-4fb8-aa1e-25bd0568d6ff.png'
)

$id = [DateTime]::Now.ToString('yyyyMMdd-HHmmss') +
    '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)

$relativeDir = 'assets/journey-' + $id
$imageDir = Join-Path $root $relativeDir
$backupDir = Join-Path $root ('.nawaya-backups\journey-' + $id)
$backupHtml = Join-Path $backupDir 'our-story.html'
$stage = Join-Path ([IO.Path]::GetTempPath()) ('Nawaya-' + $id)

$sourcePattern = '(?is)(\bsrc\s*=\s*)(["''])(.*?)\2'
$sourceRegex = New-Object System.Text.RegularExpressions.Regex($sourcePattern)
$updatedSection = $section.Value

for ($i = 2; $i -ge 0; $i--) {
    $tag = $images[$i]

    if ($sourceRegex.Matches($tag.Value).Count -ne 1) {
        throw 'An image source is missing or ambiguous. Your page was not changed.'
    }

    $replacement = '$1$2' + $relativeDir + '/' + $names[$i] + '$2'
    $newTag = $sourceRegex.Replace($tag.Value, $replacement, 1)

    $updatedSection = $updatedSection.Remove(
        $tag.Index, $tag.Length
    ).Insert($tag.Index, $newTag)
}

$updatedHtml = $html.Remove(
    $section.Index, $section.Length
).Insert($section.Index, $updatedSection)

$client = New-Object Net.WebClient
$backupReady = $false
$writeStarted = $false
$finished = $false

try {
    [IO.Directory]::CreateDirectory($stage) | Out-Null

    for ($i = 0; $i -lt 3; $i++) {
        Write-Host ('Downloading ' + $names[$i] + '...')

        $destination = Join-Path $stage $names[$i]
        $client.DownloadFile($urls[$i], $destination)

        $bytes = [IO.File]::ReadAllBytes($destination)

        if ($bytes.Length -lt 8 -or
            [BitConverter]::ToString($bytes, 0, 8) -ne
            '89-50-4E-47-0D-0A-1A-0A') {
            throw 'An image download was invalid. The temporary link may have expired.'
        }
    }

    [IO.Directory]::CreateDirectory($backupDir) | Out-Null
    Copy-Item -LiteralPath $htmlPath -Destination $backupHtml
    $backupReady = $true

    [IO.Directory]::CreateDirectory($imageDir) | Out-Null

    foreach ($name in $names) {
        Copy-Item -LiteralPath (Join-Path $stage $name) `
            -Destination (Join-Path $imageDir $name)
    }

    $writeStarted = $true
    [IO.File]::WriteAllText($htmlPath, $updatedHtml, $utf8)
    $finished = $true

    Write-Host ''
    Write-Host 'Journey images updated!' -ForegroundColor Green
    Write-Host 'The layout and other page images were left unchanged.'
    Write-Host 'Nothing was uploaded or pushed to GitHub.'
    Write-Host ('Backup: ' + $backupHtml)
    Write-Host ''
    Write-Host 'Open Our Story and press Ctrl+F5.'
}
catch {
    if ($writeStarted -and $backupReady) {
        Copy-Item -LiteralPath $backupHtml `
            -Destination $htmlPath -Force
    }

    throw
}
finally {
    $client.Dispose()

    if (Test-Path -LiteralPath $stage) {
        Remove-Item -LiteralPath $stage -Recurse -Force `
            -ErrorAction SilentlyContinue
    }

    if (!$finished -and (Test-Path -LiteralPath $imageDir)) {
        Remove-Item -LiteralPath $imageDir -Recurse -Force `
            -ErrorAction SilentlyContinue
    }
}
