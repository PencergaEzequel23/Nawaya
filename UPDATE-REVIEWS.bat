@echo off
setlocal
title Nawaya - Smooth Customer Reviews
set "NW_SELF=%~f0"
set "NW_ROOT=%~dp0"

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $text=[IO.File]::ReadAllText($env:NW_SELF); $marker='# NW_'+'SCRIPT_START'; $position=$text.LastIndexOf($marker); if($position -lt 0){throw 'Incomplete updater.'}; & ([scriptblock]::Create($text.Substring($position+$marker.Length))) } catch { Write-Host ('Update failed: '+$_.Exception.Message) -ForegroundColor Red; exit 1 }"

echo.
echo You can close this window.
timeout /t 8 >nul
exit /b

# NW_SCRIPT_START

$ErrorActionPreference = 'Stop'

$root = $env:NW_ROOT
$jsPath = Join-Path $root 'nawaya-nav-reviews.js'
$cssPath = Join-Path $root 'nawaya-nav-reviews.css'

foreach ($path in @($jsPath, $cssPath)) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
        throw 'Put this BAT beside nawaya-nav-reviews.js and nawaya-nav-reviews.css.'
    }
}

$utf8 = New-Object System.Text.UTF8Encoding($false, $true)
$js = [IO.File]::ReadAllText($jsPath, $utf8)
$css = [IO.File]::ReadAllText($cssPath, $utf8)

if ($js.Contains('NW-REVIEWS-SMOOTH-V1')) {
    Write-Host 'This smooth-review update is already installed.' -ForegroundColor Green
    return
}

# Remove the old button and its pause handling.
$controlsPattern = '(?s)  const toggle = document\.createElement\(''button''\);.*?(?=  function visibility\(\))'
$controlsRegex = New-Object System.Text.RegularExpressions.Regex($controlsPattern)

# Replace the old, incomplete looping distance.
$measurePattern = '(?s)  function measure\(\) \{\s+const last = cards\[Math\.min\(4, cards\.length - 1\)\];.*?(?=\r?\n  if \(window\.ResizeObserver\))'
$measureRegex = New-Object System.Text.RegularExpressions.Regex($measurePattern)

if ($controlsRegex.Matches($js).Count -ne 1 -or
    $measureRegex.Matches($js).Count -ne 1) {
    throw 'The local review script differs from the expected version. Nothing was changed.'
}

if (!$css.Contains('@keyframes nw-review-roll')) {
    throw 'The expected review animation was not found. Nothing was changed.'
}

$newControls = @'
  // NW-REVIEWS-SMOOTH-V1
  // Desktop: hover or keyboard focus pauses.
  // Touch: pause while interacting, then resume.
  let touching = false;
  let resumeTimer;

  function state() {
    section.dataset.nwPaused = String(touching);
    section.dataset.nwReduced = String(reduced.matches);
  }

  function releaseTouch() {
    clearTimeout(resumeTimer);

    resumeTimer = setTimeout(() => {
      touching = false;
      state();
    }, 1800);
  }

  track.addEventListener('pointerdown', event => {
    if (event.pointerType === 'mouse') return;

    clearTimeout(resumeTimer);
    touching = true;
    state();
  });

  window.addEventListener('pointerup', releaseTouch);
  window.addEventListener('pointercancel', releaseTouch);
  window.addEventListener('blur', releaseTouch);

  change(reduced, () => {
    touching = false;
    state();
  });

  track.setAttribute(
    'aria-label',
    'Customer reviews. Hover or focus to pause; scroll to read.'
  );

'@

$newMeasure = @'
  function measure() {
    // Loop through every original review before repeating.
    const firstCopy = rail.children[cards.length];

    if (!firstCopy) return;

    const distance =
      firstCopy.offsetLeft - cards[0].offsetLeft;

    if (distance <= 0) return;

    // Lower = slower. Try 32 for slower or 55 for faster.
    const pixelsPerSecond = 44;

    rail.style.setProperty(
      '--nw-review-shift',
      distance + 'px'
    );

    rail.style.setProperty(
      '--nw-review-duration',
      (distance / pixelsPerSecond) + 's'
    );
  }

'@

$updatedJs = $controlsRegex.Replace(
    $js,
    [System.Text.RegularExpressions.MatchEvaluator]{
        param($match)
        return $newControls
    },
    1
)

$updatedJs = $measureRegex.Replace(
    $updatedJs,
    [System.Text.RegularExpressions.MatchEvaluator]{
        param($match)
        return $newMeasure
    },
    1
)

# Mouse clicks should not leave the carousel permanently paused.
# Keyboard focus still pauses it for reading.
$updatedCss = $css.Replace(
    '.review-track:focus-within .nw-review-rail',
    '.review-track:focus-visible .nw-review-rail'
)

$extraCss = @'

/* NW-REVIEWS-SMOOTH-V1 */
.reviews.nw-reviews .nw-review-toggle {
  display: none !important;
}

.reviews.nw-reviews .nw-review-rail {
  animation-duration: var(--nw-review-duration, 60s);
  animation-timing-function: linear;
  animation-iteration-count: infinite;
}

.reviews.nw-reviews .review-track {
  scroll-behavior: auto;
}

.reviews.nw-reviews[data-nw-paused="true"] .nw-review-rail,
.reviews.nw-reviews[data-nw-hidden="true"] .nw-review-rail,
.reviews.nw-reviews .review-track:focus-visible .nw-review-rail {
  animation-play-state: paused;
}

@media (hover: hover) {
  .reviews.nw-reviews .review-track:hover .nw-review-rail {
    animation-play-state: paused;
  }
}

@media (prefers-reduced-motion: reduce) {
  .reviews.nw-reviews .nw-review-rail {
    animation: none !important;
    transform: none !important;
  }
}
/* END NW-REVIEWS-SMOOTH-V1 */
'@

$updatedCss += "`r`n" + $extraCss

$id = [DateTime]::Now.ToString('yyyyMMdd-HHmmss') +
    '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)

$backup = Join-Path $root ('.nawaya-backups\reviews-' + $id)
[IO.Directory]::CreateDirectory($backup) | Out-Null

$jsBackup = Join-Path $backup 'nawaya-nav-reviews.js'
$cssBackup = Join-Path $backup 'nawaya-nav-reviews.css'

Copy-Item -LiteralPath $jsPath -Destination $jsBackup
Copy-Item -LiteralPath $cssPath -Destination $cssBackup

try {
    [IO.File]::WriteAllText($jsPath, $updatedJs, $utf8)
    [IO.File]::WriteAllText($cssPath, $updatedCss, $utf8)
}
catch {
    Copy-Item -LiteralPath $jsBackup -Destination $jsPath -Force
    Copy-Item -LiteralPath $cssBackup -Destination $cssPath -Force
    throw
}

Write-Host ''
Write-Host 'Reviews updated!' -ForegroundColor Green
Write-Host '- Pause button removed'
Write-Host '- Smooth, steady movement'
Write-Host '- Hover to pause; move away to resume'
Write-Host '- Complete loop without skipping the final review'
Write-Host '- Keyboard focus and reduced-motion support retained'
Write-Host ''
Write-Host ('Backup: ' + $backup)
Write-Host 'Nothing was uploaded or pushed to GitHub.'
Write-Host 'Refresh your website with Ctrl+F5.'
