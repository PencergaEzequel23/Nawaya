@echo off
setlocal
set "NAWAYA_ROOT=C:\Users\leuqe\Desktop\nawaya2"
set "NAWAYA_BAT=%~f0"

powershell.exe -NoLogo -NoProfile -Command "$ErrorActionPreference='Stop'; try { $s=[IO.File]::ReadAllText($env:NAWAYA_BAT); $m='# NAWAYA_'+'FIX'; $i=$s.LastIndexOf($m); if($i -lt 0){throw 'The BAT is incomplete.'}; & ([scriptblock]::Create($s.Substring($i+$m.Length))); exit 0 } catch { Write-Host ('Update failed: '+$_.Exception.Message) -ForegroundColor Red; exit 1 }"
set "RESULT=%ERRORLEVEL%"
echo.
pause
exit /b %RESULT%

# NAWAYA_FIX
$root = $env:NAWAYA_ROOT
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$pattern = @'
(?im)^[\t ]*(?:<script\b(?=[^>]*\bsrc\s*=\s*["'](?:\./)?nwc-fixed\.js(?:\?[^"']*)?["'])[^>]*>\s*</script>|<link\b(?=[^>]*\bhref\s*=\s*["'](?:\./)?nwc-fixed\.css(?:\?[^"']*)?["'])[^>]*>)[\t ]*(?:\r?\n|$)
'@

$pending = [ordered]@{}
foreach ($name in @('index.html', 'menu.html')) {
    $path = Join-Path $root $name
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing $path. Check NAWAYA_ROOT at the top of the BAT."
    }
    $before = [IO.File]::ReadAllText($path, $utf8)
    if ($before -notmatch '(?i)<h2\b[^>]*>\s*Best Seller Drinks\s*</h2>') {
        throw "$name does not contain the Best Seller Drinks heading. Nothing was changed."
    }
    $after = [regex]::Replace($before, $pattern, '')
    if ($after -cne $before) { $pending[$name] = $after }
}

if ($pending.Count -eq 0) {
    Write-Host 'The old carousel override is already disabled on both pages.'
    return
}

$stamp = 'remove-old-featured-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
$backup = Join-Path (Join-Path $root '.nawaya-backups') $stamp
[void][IO.Directory]::CreateDirectory($backup)

foreach ($name in $pending.Keys) {
    [IO.File]::Copy((Join-Path $root $name), (Join-Path $backup $name))
}

$attempted = @()
try {
    foreach ($name in $pending.Keys) {
        $attempted += $name
        [IO.File]::WriteAllText((Join-Path $root $name), $pending[$name], $utf8)
    }
} catch {
    foreach ($name in $attempted) {
        try { [IO.File]::Copy((Join-Path $backup $name), (Join-Path $root $name), $true) }
        catch { Write-Warning "Could not restore $name automatically. Backup: $backup" }
    }
    throw
}

Write-Host 'Done. The old Featured Drinks override was removed.' -ForegroundColor Green
Write-Host "Backup: $backup"
Write-Host 'Reopen your local homepage and Menu, then press Ctrl+F5.'
