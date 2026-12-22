@echo off
setlocal
set "ROOT=%~dp0"
set "ROOT=%ROOT:~0,-1%"

rem Prefer .cli (local dev runtime); fall back to runtime\ (bundled in the GitHub repo)
set "RT=%ROOT%\.cli"
if not exist "%RT%\UrhoXRuntime.exe" if exist "%ROOT%\runtime\UrhoXRuntime.exe" set "RT=%ROOT%\runtime"

if not exist "%RT%\UrhoXRuntime.exe" (
    echo.
    echo [ERROR] Missing UrhoXRuntime.
    echo Put the UrhoXRuntime package into "%ROOT%\runtime\" or "%ROOT%\.cli\" first, then run this file again.
    echo Download for Windows: https://urhox-demo-platform.spark.xd.com/runtime/windows/latest/UrhoXRuntime.zip
    pause
    exit /b 1
)

rem The runtime requires a ResCache directory (shader cache); create it if missing.
if not exist "%RT%\ResCache" mkdir "%RT%\ResCache"

cd /d "%RT%"
start "" "UrhoXRuntime.exe" main.lua "-tapcode_dir=%ROOT%" -tool_mode -x 1280 -y 720
endlocal
