@echo off
setlocal
set "NAWAYA_ROOT=C:\Users\leuqe\Desktop\nawaya2"
set "NAWAYA_BAT=%~f0"

powershell.exe -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop'; try { $s=[IO.File]::ReadAllText($env:NAWAYA_BAT); $m='# NAWAYA_'+'CAROUSEL'; $i=$s.LastIndexOf($m); if($i -lt 0){throw 'The BAT is incomplete.'}; & ([scriptblock]::Create($s.Substring($i+$m.Length))); exit 0 } catch { Write-Host ('Update failed: '+$_.Exception.Message) -ForegroundColor Red; exit 1 }"
set "RESULT=%ERRORLEVEL%"
echo.
pause
exit /b %RESULT%

# NAWAYA_CAROUSEL
$root = $env:NAWAYA_ROOT
$utf8 = [Text.UTF8Encoding]::new($false, $true)

function Read-Site($name) {
    $path = Join-Path $root $name
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing $path. Check the folder at the top of the BAT."
    }
    [IO.File]::ReadAllText($path, $utf8)
}

function Patch-One($text, $pattern, $replacement, $label) {
    $rx = [regex]$pattern
    if ($rx.Matches($text).Count -ne 1) {
        throw "Could not find exactly one $label. No changes were written."
    }
    $rx.Replace($text, $replacement, 1)
}

$carouselJs = Read-Site 'nwc-fixed.js'
$carouselCss = Read-Site 'nwc-fixed.css'

foreach ($drink in @('lychee', 'sunset', 'matcha')) {
    $asset = Join-Path $root "assets\transparent-products\$drink.png"
    if (!(Test-Path -LiteralPath $asset -PathType Leaf)) {
        throw "Missing drink image: $asset"
    }
}

# The l/r/t/b values are the visible image bounds, not the canvas size.
$data = @'
const cups = {
  sunset: {w:374,h:667,l:31,r:321,t:124,b:571},
  matcha: {w:413,h:604,l:24,r:405,t:28,b:574},
  lychee: {w:429,h:582,l:62,r:387,t:69,b:522}
};

const drinks = [
  ['sunset', 'Sunset Caramel Macchiato', 'Balanced sweet and salty caramel coffee'],
  ['matcha', 'Matcha Serenity Latte', 'Blend of earthy, sweet, and savory flavor'],
  ['lychee', 'Lychee Soda', 'Lychee flavored soda']
];
'@

$carouselJs = Patch-One $carouselJs '(?s)const cups\s*=\s*\{.*?\};\s*const drinks\s*=\s*\[.*?\];' $data 'legacy drink data'
$carouselJs = Patch-One $carouselJs '\(n % 4 \+ 4\) % 4' '(n % drinks.length + drinks.length) % drinks.length' 'carousel wrap calculation'
$carouselJs = Patch-One $carouselJs 'if \(difference > 2\)' 'if (difference > drinks.length / 2)' 'dot navigation calculation'
$carouselJs = Patch-One $carouselJs 'difference -= 4;' 'difference -= drinks.length;' 'dot wrap calculation'
$carouselJs = Patch-One $carouselJs '600,\s*stage\.clientWidth \* 0\.60' '540, stage.clientWidth * 0.66' 'responsive stage size'
$carouselJs = $carouselJs.Replace('Featured Drinks', 'Best Seller Drinks')
$carouselJs = $carouselJs.Replace('featured drink', 'best seller drink')
$carouselJs = $carouselJs.Replace('0.56', '0.64')
$carouselJs = $carouselJs.Replace('stage.clientWidth * 0.34', 'stage.clientWidth * 0.38')
$carouselJs = $carouselJs.Replace('c.b - c.t + 1', 'c.b - c.t')
$carouselJs = $carouselJs.Replace('300 - c.w * k / 2', '300 - (c.l + c.r) * k / 2')
$carouselJs = $carouselJs.Replace('&#10094;', '&#9664;').Replace('&#10095;', '&#9654;')

$carouselCss += @'

/* Best Seller styling on both pages */
.nwc-featured > h2 {
  font-size: clamp(28px, 3.05vw, 44px);
}
.nwc-featured .nwc-row {
  margin-top: 14px;
}
.nwc-featured .nwc-arrow {
  font-size: clamp(16px, 2vw, 27px);
}
.nwc-featured .nwc-caption {
  min-height: 0;
  margin-top: 12px;
}
.nwc-featured .nwc-title {
  font-size: clamp(19px, 2.1vw, 30px);
}
.nwc-featured .nwc-description {
  margin-top: 6px;
  font-size: clamp(15px, 1.45vw, 20px);
}
.nwc-featured .nwc-dots {
  margin: 6px 0 10px;
}
.nwc-featured .nwc-link {
  display: inline-block;
  padding: 8px 18px;
  border-radius: 999px;
  background: #141311;
  color: #fff;
  text-decoration: none;
}
.nwc-featured .nwc-link:hover {
  background: #32251d;
}
'@

# Remove previous carousel includes before adding the new pair.
$oldTags = @'
(?im)^[\t ]*(?:<script\b(?=[^>]*\bsrc\s*=\s*["'](?:\./)?(?:nwc-fixed|nawaya-best-sellers)\.js(?:\?[^"']*)?["'])[^>]*>\s*</script>|<link\b(?=[^>]*\bhref\s*=\s*["'](?:\./)?(?:nwc-fixed|nawaya-best-sellers)\.css(?:\?[^"']*)?["'])[^>]*>)[\t ]*(?:\r?\n|$)
'@

$includes = @'
<link rel="stylesheet" href="nawaya-best-sellers.css?v=1">
<script src="nawaya-best-sellers.js?v=1" defer></script>
</head>
'@

$pending = [ordered]@{
    'nawaya-best-sellers.js' = $carouselJs
    'nawaya-best-sellers.css' = $carouselCss
}
foreach ($page in @('index.html', 'menu.html')) {
    $html = Read-Site $page
    if ($html -notmatch '(?i)<h2\b[^>]*>\s*Best Seller Drinks\s*</h2>') {
        throw "The expected Best Seller Drinks section was not found in $page."
    }
    $html = [regex]::Replace($html, $oldTags, '')
    $pending[$page] = Patch-One $html '(?i)</head>' $includes "head closing tag in $page"
}

$stamp = 'best-seller-carousel-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
$backup = Join-Path (Join-Path $root '.nawaya-backups') $stamp
[void][IO.Directory]::CreateDirectory($backup)

$existed = @{}
foreach ($name in $pending.Keys) {
    $path = Join-Path $root $name
    $existed[$name] = [IO.File]::Exists($path)
    if ($existed[$name]) {
        [IO.File]::Copy($path, (Join-Path $backup $name))
    }
}

$attempted = @()
try {
    foreach ($name in $pending.Keys) {
        $attempted += $name
        [IO.File]::WriteAllText((Join-Path $root $name), $pending[$name], $utf8)
    }
} catch {
    foreach ($name in $attempted) {
        $path = Join-Path $root $name
        try {
            if ($existed[$name]) {
                [IO.File]::Copy((Join-Path $backup $name), $path, $true)
            } else {
                [IO.File]::Delete($path)
            }
        } catch {
            Write-Warning "Could not restore $name automatically. Backup: $backup"
        }
    }
    throw
}

Write-Host 'Done. Best Seller carousel restored on the homepage and Menu.' -ForegroundColor Green
Write-Host "Backup: $backup"
Write-Host 'Open both local pages and press Ctrl+F5 to reload.'
