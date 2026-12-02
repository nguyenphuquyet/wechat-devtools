@echo off
setlocal EnableExtensions
chcp 65001 >nul

set "ROOT=%~dp0.."
for %%I in ("%ROOT%") do set "ROOT=%%~fI"

set "PACKAGE_DIR=%ROOT%\resources\app.asar.unpacked"

if not exist "%PACKAGE_DIR%\js\common\cli\index.js" (
  echo [wechat-devtools-cli] CLI entry not found. Run tools\setup-wechat-devtools.ps1 first.
  echo [wechat-devtools-cli] Khong tim thay CLI. Hay chay tools\setup-wechat-devtools.ps1 truoc.
  exit /b 1
)

if not defined WECHAT_DEVTOOLS_DATA_DIR set "WECHAT_DEVTOOLS_DATA_DIR=%LOCALAPPDATA%\wechat-devtools"
set "APPDATA=%WECHAT_DEVTOOLS_DATA_DIR%"
set "USERPROFILE=%WECHAT_DEVTOOLS_DATA_DIR%"
set "WECHAT_DEVTOOLS_DIR=%ROOT%\electron"
set "PATH=%ROOT%\bin;%ROOT%\electron;%PATH%"

if not exist "%WECHAT_DEVTOOLS_DATA_DIR%\app\Default" mkdir "%WECHAT_DEVTOOLS_DATA_DIR%\app\Default" 2>nul

cd /d "%ROOT%\bin"
call "%ROOT%\bin\node.cmd" "%PACKAGE_DIR%\js\common\cli\index.js" %*
exit /b %ERRORLEVEL%
