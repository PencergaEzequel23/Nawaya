@echo off
setlocal EnableExtensions DisableDelayedExpansion
title Nawaya - GitHub Sync
set "TARGET=C:\Users\leuqe\Desktop\nawaya2"
set "REPO=https://github.com/PencergaEzequel23/Nawaya.git"

cd /d "%SystemRoot%" || goto :fail
where git >nul 2>&1 || (
    echo Git is not installed or is not in PATH.
    echo Install Git for Windows from https://git-scm.com/download/win
    goto :fail
)

echo Repository: %REPO%
echo Destination: %TARGET%
echo.
echo WARNING: Local changes and extra files, including .env and node_modules,
echo will be deleted. Save anything important first.
echo Keep this BAT file outside the destination folder.
choice /C YN /N /M "Overwrite the local folder with GitHub? [Y/N] "
if errorlevel 2 goto :cancel
if not errorlevel 1 goto :cancel

rem Reuse an ordinary Git checkout only if its origin is the requested repo.
if not exist "%TARGET%\.git\config" goto :fresh
set "ORIGIN="
for /f "delims=" %%G in ('git -C "%TARGET%" config --local --get remote.origin.url 2^>nul') do set "ORIGIN=%%G"
if /i "%ORIGIN%"=="%REPO%" goto :update
if /i "%ORIGIN%"=="https://github.com/PencergaEzequel23/Nawaya" goto :update
goto :fresh

:update
echo.
echo Fetching updates from GitHub...
git -C "%TARGET%" fetch --prune origin "+refs/heads/*:refs/remotes/origin/*" || goto :fail
git -C "%TARGET%" remote set-head origin --auto || goto :fail
set "REMOTE_HEAD="
for /f "delims=" %%G in ('git -C "%TARGET%" symbolic-ref --short refs/remotes/origin/HEAD') do set "REMOTE_HEAD=%%G"
if not defined REMOTE_HEAD goto :fail
set "BRANCH=%REMOTE_HEAD:~7%"
echo Resetting local files to %REMOTE_HEAD%...
git -C "%TARGET%" checkout -f -B "%BRANCH%" "%REMOTE_HEAD%" || goto :fail
git -C "%TARGET%" reset --hard "%REMOTE_HEAD%" || goto :fail
git -C "%TARGET%" clean -ffdx || goto :fail
git -C "%TARGET%" submodule sync --recursive || goto :fail
git -C "%TARGET%" submodule update --init --recursive --force || goto :fail
git -C "%TARGET%" submodule foreach --recursive "git reset --hard && git clean -ffdx" || goto :fail
goto :success

:fresh
rem Clone first so a network/authentication failure cannot erase the old folder.
set "STAGE=%TARGET%.clone-%RANDOM%-%RANDOM%"
set "BACKUP=%TARGET%.old-%RANDOM%-%RANDOM%"
if exist "%STAGE%" goto :fail
if exist "%BACKUP%" goto :fail
echo.
echo Cloning a fresh copy before replacing the destination...
git clone --recurse-submodules "%REPO%" "%STAGE%" || goto :clone_failed
if not exist "%TARGET%" goto :install
move "%TARGET%" "%BACKUP%" >nul || goto :swap_failed
:install
move "%STAGE%" "%TARGET%" >nul || goto :restore
if not exist "%BACKUP%" goto :success
rmdir /s /q "%BACKUP%"
if exist "%BACKUP%" goto :cleanup_warning
goto :success

:restore
echo Could not install the fresh clone.
if not exist "%BACKUP%" goto :swap_failed
if exist "%TARGET%" goto :swap_failed
move "%BACKUP%" "%TARGET%" >nul
:swap_failed
echo Replacement did not finish. Check these paths before deleting anything:
echo %TARGET%
echo %STAGE%
echo %BACKUP%
goto :fail

:clone_failed
if exist "%STAGE%" rmdir /s /q "%STAGE%"
echo Clone failed. Original destination was not replaced.
goto :fail

:cleanup_warning
echo GitHub files are installed, but the old backup could not be fully deleted:
echo %BACKUP%
pause
exit /b 1

:success
echo.
echo SUCCESS: Local working files now match the GitHub default branch.
git -C "%TARGET%" log -1 --oneline
echo.
pause
exit /b 0

:cancel
echo Cancelled. No files changed.
pause
exit /b 0

:fail
echo.
echo Sync failed. Review the error above before running again.
pause
exit /b 1
