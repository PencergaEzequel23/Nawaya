@echo off
setlocal
title Nawaya Local Website Updater
set "NAWAYA_ROOT=C:\Users\leuqe\Desktop\nawaya2"
set "NAWAYA_BAT=%~f0"

powershell.exe -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop'; try { $s=[IO.File]::ReadAllText($env:NAWAYA_BAT); $m='# NAWAYA_'+'POWERSHELL'; $i=$s.LastIndexOf($m); if($i -lt 0){throw 'The BAT is incomplete.'}; & ([scriptblock]::Create($s.Substring($i+$m.Length))); exit 0 } catch { Write-Host ('Update failed: '+$_.Exception.Message) -ForegroundColor Red; exit 1 }"
set "RESULT=%ERRORLEVEL%"
echo.
pause
exit /b %RESULT%

# NAWAYA_POWERSHELL
$root = $env:NAWAYA_ROOT
$utf8 = [Text.UTF8Encoding]::new($false, $true)

function Read-Local($name) {
    $path = Join-Path $root $name
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing $path. Check NAWAYA_ROOT at the top of the BAT."
    }
    [IO.File]::ReadAllText($path, $utf8)
}

function Patch($text, $pattern, $replacement, $label) {
    $rx = [regex]$pattern
    if ($rx.Matches($text).Count -ne 1) {
        throw "Could not locate exactly one $label. No website changes were written."
    }
    $rx.Replace($text, $replacement, 1)
}

function Escape-Html($text) { [Net.WebUtility]::HtmlEncode($text) }

Write-Host "Updating only: $root"
$homepageHtml = Read-Local 'index.html'
$menuHtml = Read-Local 'menu.html'
$menuJs = Read-Local 'menu.js'

$homepageHtml = Patch $homepageHtml '(<h2 id="menu-title">)(?:Featured|Best Seller) Drinks(</h2>)' '${1}Best Seller Drinks$2' 'homepage drinks heading'
$homepageHtml = Patch $homepageHtml '(?i)\bDouble Shot of (?:Expresso|Espresso)\b' 'Double Shot of Espresso' 'espresso card title'
$menuHtml = Patch $menuHtml '(<h2 id="menu-featured-title">)(?:Featured|Best Seller) Drinks(</h2>)' '${1}Best Seller Drinks$2' 'Menu drinks heading'
$menuHtml = Patch $menuHtml '(?i)(<a\b[^>]*\bhref="#fruit-soda"[^>]*>)\s*Fruit (?:Teas?|Soda)\s*(</a>)' '${1}Fruit Soda$2' 'Fruit Soda selection'
$menuHtml = $menuHtml.Replace('featured drink"', 'best seller drink"')

$rename = Read-Host 'Use Coffee and Non-Coffee as the category labels? [Y/n]'
if ($rename -notmatch '^(n|no)$') {
    $menuHtml = Patch $menuHtml '(<a\b[^>]*\bhref="#iced-coffee"[^>]*>)(?:Iced )?Coffee(</a>)' '${1}Coffee$2' 'Coffee selection'
    $menuHtml = Patch $menuHtml '(<a\b[^>]*\bhref="#non-coffee"[^>]*>)Non\s*-?\s*Coffee(</a>)' '${1}Non-Coffee$2' 'Non-Coffee selection'
    $menuJs = Patch $menuJs '(id:\s*"iced-coffee",\s*title:\s*")(?:Iced )?Coffee(")' '${1}Coffee$2' 'Coffee category heading'
    $menuJs = Patch $menuJs '(id:\s*"non-coffee",\s*title:\s*")Non\s*-?\s*Coffee(")' '${1}Non-Coffee$2' 'Non-Coffee category heading'
}

$drinks = [ordered]@{}
$drinkData = [regex]::Split($menuJs, '(?m)^\s*id:\s*"takoyaki"')[0]
foreach ($m in [regex]::Matches($drinkData, '(?m)^\s*\["([a-z0-9-]+)",\s*"([^"\r\n]+)",\s*"([^"\r\n]*)"\]')) {
    $drinks[$m.Groups[1].Value] = @{
        Name = $m.Groups[2].Value
        Description = $m.Groups[3].Value
    }
}
if (!$drinks.Contains('apple') -or $drinks.Count -lt 3) {
    throw 'Could not read the local drink catalogue in menu.js.'
}

Write-Host "`nAvailable drinks (enter the IDs on the left):"
foreach ($id in $drinks.Keys) {
    Write-Host ('  {0,-18} {1}' -f $id, $drinks[$id].Name)
}

function Pick-Drinks($question, $min, $max, $fallback) {
    while ($true) {
        $answer = Read-Host $question
        if ([string]::IsNullOrWhiteSpace($answer)) {
            if ($null -ne $fallback) { return $fallback }
            Write-Host "Enter $min to $max drink IDs." -ForegroundColor Yellow
            continue
        }
        $ids = @($answer.Trim().ToLowerInvariant() -split '[,\s]+' | Where-Object { $_ })
        $unknown = @($ids | Where-Object { !$drinks.Contains($_) })
        $unique = @($ids | Select-Object -Unique)
        if ($ids.Count -ge $min -and $ids.Count -le $max -and
            $unknown.Count -eq 0 -and $unique.Count -eq $ids.Count) {
            return $ids
        }
        Write-Host "Enter $min to $max different IDs from the list." -ForegroundColor Yellow
    }
}

$menuIds = @(Pick-Drinks 'Menu Best Sellers: enter 3 or 4 IDs in order, separated by commas' 3 4 $null)
$homepageIds = @(Pick-Drinks 'Homepage Best Sellers: enter 3 IDs (left, center, right), or press Enter to use the first 3 from Menu' 3 3 ($menuIds[0..2]))

foreach ($id in $menuIds) {
    if (!(Test-Path -LiteralPath (Join-Path $root "assets\menu\$id.png") -PathType Leaf)) {
        throw "Missing Menu image: assets\menu\$id.png"
    }
}
$lineup = ($menuIds | ForEach-Object { '"' + $_ + '"' }) -join ', '
$menuJs = Patch $menuJs '(?s)(const featured\s*=\s*)\[[^\]]*\](\s*;)' ('${1}[' + $lineup + ']$2') 'Menu carousel lineup'

$positions = @('left', 'center', 'right')
$cards = @()
$captions = @()
$dots = @()
$list = @()
for ($i = 0; $i -lt 3; $i++) {
    $n = $i + 1
    $id = $homepageIds[$i]
    $name = Escape-Html $drinks[$id].Name
    $desc = Escape-Html $drinks[$id].Description
    $src = "assets/transparent-products/$id.png"
    if (!(Test-Path -LiteralPath (Join-Path $root $src) -PathType Leaf)) {
        throw "Missing homepage image: $src"
    }
    $cards += ('          <label class="drink drink-{0}" for="drink-{1}"><img src="{2}" alt="" loading="lazy"><span class="sr-only">Select {3}</span></label>' -f $positions[$i], $n, $src, $name)
    $captions += ('        <div class="drink-description description-{0}"><h3>{1}</h3><p>{2}</p></div>' -f $n, $name, $desc)
    $dots += ('          <label for="drink-{0}"><span class="sr-only">{1}</span></label>' -f $n, $name)
    $list += ('          <li>{0}</li>' -f $name)
}

$carousel = @"
<div class="drink-carousel">
        <input class="drink-radio" type="radio" name="drink" id="drink-1">
        <input class="drink-radio" type="radio" name="drink" id="drink-2" checked>
        <input class="drink-radio" type="radio" name="drink" id="drink-3">
        <div class="drink-stage">
$($cards -join "`r`n")
        </div>
$($captions -join "`r`n")
        <div class="carousel-dots" aria-label="Choose a best seller drink">
$($dots -join "`r`n")
        </div>
      </div>
"@

$homepageHtml = Patch $homepageHtml '(?s)<div class="drink-carousel">.*?(?=\s*<a class="text-link" href="#drink-list">)' ($carousel.Replace('$', '$$')) 'homepage carousel'
$details = '${1}<summary>View best seller drinks</summary>' + "`r`n        <ul>`r`n" + (($list -join "`r`n").Replace('$', '$$')) + "`r`n        </ul>" + '$2'
$homepageHtml = Patch $homepageHtml '(?s)(<details class="menu-list" id="drink-list">\s*)<summary>[^<]*</summary>\s*<ul>.*?</ul>(\s*</details>)' $details 'homepage drink list'

$pending = [ordered]@{
    'index.html' = $utf8.GetBytes($homepageHtml)
    'menu.html'  = $utf8.GetBytes($menuHtml)
    'menu.js'    = $utf8.GetBytes($menuJs)
}

Write-Host "`nPreparing green Apple Soda images..."
Add-Type -AssemblyName System.Drawing
$found = 0
foreach ($relative in @(
    'assets\menu\apple.png',
    'assets\menu\apple-white.png',
    'assets\transparent-products\apple.png',
    'assets\normalized-menu\apple-normalized.png'
)) {
    $path = Join-Path $root $relative
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
    $found++
    $source = [Drawing.Bitmap]::new($path)
    $bitmap = $null
    $stream = $null
    try {
        $area = [Drawing.Rectangle]::new(0, 0, $source.Width, $source.Height)
        $bitmap = $source.Clone($area, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $changed = $false
        for ($y = 0; $y -lt $bitmap.Height; $y++) {
            for ($x = 0; $x -lt $bitmap.Width; $x++) {
                $p = $bitmap.GetPixel($x, $y)
                if ($p.A -eq 0) { continue }
                $h = $p.GetHue()
                if ($h -lt 31 -or $h -gt 68 -or $p.GetSaturation() -lt 0.32 -or
                    $p.GetBrightness() -lt 0.28) { continue }
                $lo = [Math]::Min([int]$p.R, [Math]::Min([int]$p.G, [int]$p.B))
                $hi = [Math]::Max([int]$p.R, [Math]::Max([int]$p.G, [int]$p.B))
                $r = [int]($lo + ($hi - $lo) * (0.68 - ($h - 31) * 0.008))
                $b = [int]($lo + ($hi - $lo) * 0.12)
                $bitmap.SetPixel($x, $y, [Drawing.Color]::FromArgb($p.A, $r, $hi, $b))
                $changed = $true
            }
        }
        if ($changed) {
            $stream = [IO.MemoryStream]::new()
            $bitmap.Save($stream, [Drawing.Imaging.ImageFormat]::Png)
            $pending[$relative] = $stream.ToArray()
        }
    } finally {
        if ($null -ne $stream) { $stream.Dispose() }
        if ($null -ne $bitmap) { $bitmap.Dispose() }
        $source.Dispose()
    }
}
if ($found -eq 0) { throw 'No Apple Soda images were found in the local website folder.' }

$stamp = 'menu-home-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$backup = Join-Path (Join-Path $root '.nawaya-backups') $stamp
foreach ($relative in $pending.Keys) {
    $dest = Join-Path $backup $relative
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)) | Out-Null
    [IO.File]::Copy((Join-Path $root $relative), $dest)
}

$attempted = @()
try {
    foreach ($relative in $pending.Keys) {
        $attempted += $relative
        [IO.File]::WriteAllBytes((Join-Path $root $relative), $pending[$relative])
    }
} catch {
    $reason = $_.Exception.Message
    $failed = @()
    foreach ($relative in $attempted) {
        try { [IO.File]::Copy((Join-Path $backup $relative), (Join-Path $root $relative), $true) }
        catch { $failed += $relative }
    }
    if ($failed.Count -gt 0) {
        throw "Could not restore $($failed -join ', '). Recover the originals from $backup."
    }
    throw "Write failed. The originals were restored. Details: $reason"
}

Write-Host "`nDone. Only your local Nawaya website was updated." -ForegroundColor Green
Write-Host "Backup: $backup"
Write-Host 'Open the homepage and Menu locally, then press Ctrl+F5 to refresh.'
