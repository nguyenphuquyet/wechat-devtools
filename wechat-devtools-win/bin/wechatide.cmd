@echo off
setlocal EnableExtensions
chcp 65001 >nul

set "ROOT=%~dp0.."
for %%I in ("%ROOT%") do set "ROOT=%%~fI"

if not defined USERPROFILE set "USERPROFILE=%USERPROFILE%"

rem See bin\wechat-devtools.cmd: release archives ship resources\ at the root,
rem so restore the junction Electron expects next to the runtime.
if not exist "%ROOT%\electron\resources" (
  if exist "%ROOT%\resources" (
    mklink /J "%ROOT%\electron\resources" "%ROOT%\resources" >nul 2>&1
  )
)

set "ELECTRON_BASE_APP_PATH=%ROOT%\electron\resources\app.asar"

set "CLI=%ROOT%\resources\app.asar.unpacked\js\common\cli\skill-index.js"
if not exist "%CLI%" (
  echo [wechatide] skill-index.js not found. Run tools\setup-wechat-devtools.ps1 first.
  echo [wechatide] Khong tim thay skill-index.js. Hay chay tools\setup-wechat-devtools.ps1 truoc.
  exit /b 1
)

call "%ROOT%\bin\node.cmd" "%CLI%" %*
exit /b %ERRORLEVEL%
