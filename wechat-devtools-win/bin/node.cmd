@echo off
setlocal EnableExtensions
chcp 65001 >nul

set "ROOT=%~dp0.."
for %%I in ("%ROOT%") do set "ROOT=%%~fI"

rem Same runtime as the IDE launcher; it is a renamed Electron binary, see
rem Confirm-ElectronExecutable in tools\common.ps1.
set "ELECTRON_EXE=%ROOT%\electron\wechat-devtools.exe"
if not exist "%ELECTRON_EXE%" (
  echo [wechat-devtools] wechat-devtools.exe not found. Run tools\setup-wechat-devtools.ps1 first.
  echo [wechat-devtools] Khong tim thay wechat-devtools.exe. Hay chay tools\setup-wechat-devtools.ps1 truoc.
  exit /b 1
)

set "ELECTRON_RUN_AS_NODE=1"
set "BOOTSTRAP=const e=process.argv[1],a=process.argv.slice(2).filter(function(x){return x!=='--electron'});if(!process.env.cwd)process.env.cwd=process.cwd();process.argv=[process.execPath,e,'--electron'].concat(a);require(e)"

"%ELECTRON_EXE%" -e "%BOOTSTRAP%" %*
exit /b %ERRORLEVEL%
