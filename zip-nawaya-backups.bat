@echo off
setlocal
set "NW_ZIP_SCRIPT=%~f0"
powershell.exe -NoLogo -NoProfile -Command "try { $s=[IO.File]::ReadAllText($env:NW_ZIP_SCRIPT); $p=$s -split '(?m)^:POWERSHELL_START\r?$',2; & ([scriptblock]::Create($p[1])) } catch { Write-Host $_ -ForegroundColor Red; exit 1 }"
set "RESULT=%ERRORLEVEL%"
echo.
pause
exit /b %RESULT%

:POWERSHELL_START
$ErrorActionPreference = 'Stop'
$zip = $null

try {
    $root = [IO.Path]::GetDirectoryName($env:NW_ZIP_SCRIPT)

    $items = @(Get-ChildItem -LiteralPath $root | Where-Object {
        ($_.PSIsContainer -and $_.Name -like 'backup-*') -or
        (!$_.PSIsContainer -and $_.Name -like '*.bak')
    })

    if ($items.Count -eq 0) {
        Write-Host 'No backup-* folders or .bak copies found beside this installer.'
        exit 0
    }

    $parent = [IO.Directory]::GetParent($root)
    if ($null -eq $parent) {
        throw 'Put this installer inside your website folder, not a drive root.'
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $suffix = [guid]::NewGuid().ToString('N').Substring(0, 6)
    $zip = Join-Path $parent.FullName "Nawaya-backups-$stamp-$suffix.zip"

    Write-Host "Zipping $($items.Count) backup items. Please wait..."

    Compress-Archive -LiteralPath $items.FullName `
        -DestinationPath $zip -CompressionLevel Optimal

    Write-Host ''
    Write-Host 'Backup ZIP created successfully.' -ForegroundColor Green
    Write-Host "Saved here: $zip"
    Write-Host 'Your original backups and website were not changed.'
    Write-Host 'Nothing was uploaded to GitHub.'
    Write-Host 'Open the ZIP and check its contents before deleting any originals.'
    exit 0
}
catch {
    if ($zip -and (Test-Path -LiteralPath $zip -PathType Leaf)) {
        Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
    }

    Write-Host "ZIP creation failed: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Your original backups were not deleted.'
    exit 1
}
