@echo off
setlocal
set "NAWAYA_UPDATE_SELF=%~f0"
set "NAWAYA_UPDATE_ROOT=%~dp0"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "try { $ErrorActionPreference = 'Stop'; $text = [IO.File]::ReadAllText($env:NAWAYA_UPDATE_SELF); $marker = '# POWERSHELL_PAYLOAD'; $start = $text.LastIndexOf($marker); if ($start -lt 0) { throw 'Update payload is missing.' }; & ([scriptblock]::Create($text.Substring($start + $marker.Length))); exit 0 } catch { Write-Host ('Update failed: ' + $_.Exception.Message) -ForegroundColor Red; exit 1 }"

if errorlevel 1 (
  echo Update was not completed. Review the message above.
  pause
  exit /b 1
)

pause
exit /b 0

# POWERSHELL_PAYLOAD
$root = $env:NAWAYA_UPDATE_ROOT
$cssPath = Join-Path $root 'stores.css'
$htmlPath = Join-Path $root 'stores.html'

if (!(Test-Path -LiteralPath $cssPath -PathType Leaf) -or !(Test-Path -LiteralPath $htmlPath -PathType Leaf)) {
    throw 'Place this BAT beside stores.html and stores.css, then run it again.'
}

$css = [IO.File]::ReadAllText($cssPath)
$html = [IO.File]::ReadAllText($htmlPath)

if (!$css.Contains('.stores-map-panel') -or !$html.Contains('stores-map-panel')) {
    throw 'Expected Nawaya map layout was not found. Nothing was changed.'
}

$tag = '/* NW-STORES-STICKY-MAP-V1 */'

if ($css.Contains($tag)) {
    Write-Host 'Sticky map is already installed. Refresh with Ctrl+F5.'
    return
}

$addition = @'

/* NW-STORES-STICKY-MAP-V1 */
/* Two-column layout only; mobile remains unchanged. */
@media (min-width: 761px) {
  .stores-page .stores-map-panel {
    position: sticky;
    top: calc(var(--nw-header-height, 97px) + 20px);
    align-self: start;
    margin: 0;
  }

  .stores-page .stores-map-panel img {
    width: 100%;
    height: auto;
    max-height: calc(100vh - var(--nw-header-height, 97px) - 40px);
    max-height: calc(100dvh - var(--nw-header-height, 97px) - 40px);
    object-fit: contain;
    object-position: center top;
  }
}
/* END NW-STORES-STICKY-MAP-V1 */
'@

$backup = $cssPath + '.before-sticky-map.bak'

if (!(Test-Path -LiteralPath $backup)) {
    Copy-Item -LiteralPath $cssPath -Destination $backup -ErrorAction Stop
}

$encoding = New-Object System.Text.UTF8Encoding($false)
[IO.File]::AppendAllText($cssPath, "`r`n" + $addition + "`r`n", $encoding)

Write-Host 'Sticky map update installed!' -ForegroundColor Green
Write-Host 'The map sticks below navigation and stops before the footer.'
Write-Host 'Mobile layout is unchanged.'
Write-Host 'Backup: stores.css.before-sticky-map.bak'
Write-Host 'Refresh with Ctrl+F5. Publish the updated stores.css when ready.'
