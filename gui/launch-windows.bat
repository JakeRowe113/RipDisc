@echo off
setlocal
REM Launch RipDisc standalone Electron GUI on Windows.
REM Caches Electron locally in %LOCALAPPDATA%\RipDiscGUI so node_modules is never written to a network share.

set "APP_DIR=%~dp0"
if "%APP_DIR:~-1%"=="\" set "APP_DIR=%APP_DIR:~0,-1%"
set "RUNTIME_DIR=%LOCALAPPDATA%\RipDiscGUI"
set "ELECTRON_BIN=%RUNTIME_DIR%\node_modules\.bin\electron.cmd"

if not exist "%ELECTRON_BIN%" (
    where npm >nul 2>&1
    if errorlevel 1 (
        echo Error: Node.js / npm is required to run RipDisc GUI.
        echo Download Node.js LTS from https://nodejs.org/
        pause
        exit /b 1
    )
    echo First-time setup: installing Electron runtime into "%RUNTIME_DIR%"...
    if not exist "%RUNTIME_DIR%" mkdir "%RUNTIME_DIR%"
    if not exist "%RUNTIME_DIR%\package.json" (
        echo {"name":"ripdisc-gui-runtime","private":true}> "%RUNTIME_DIR%\package.json"
    )
    pushd "%RUNTIME_DIR%"
    call npm install --no-audit --no-fund electron
    popd
)

start "" /B "%ELECTRON_BIN%" "%APP_DIR%"
endlocal
