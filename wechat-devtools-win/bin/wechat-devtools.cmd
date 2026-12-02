@echo off
setlocal EnableExtensions
rem UTF-8 console so the IDE's Chinese logs are readable.
chcp 65001 >nul

set "ROOT=%~dp0.."
for %%I in ("%ROOT%") do set "ROOT=%%~fI"

rem The runtime must not be called electron.exe: the bundled code treats that
rem name as a development build and then fails to resolve js/libs. See
rem Confirm-ElectronExecutable in tools\common.ps1.
set "ELECTRON_EXE=%ROOT%\electron\wechat-devtools.exe"

if not exist "%ELECTRON_EXE%" (
  echo [wechat-devtools] wechat-devtools.exe not found. Run tools\setup-wechat-devtools.ps1 first.
  echo [wechat-devtools] Khong tim thay wechat-devtools.exe. Hay chay tools\setup-wechat-devtools.ps1 truoc.
  exit /b 1
)
if not exist "%ROOT%\resources\app.asar" (
  echo [wechat-devtools] resources\app.asar not found. Run tools\setup-wechat-devtools.ps1 first.
  echo [wechat-devtools] Khong tim thay resources\app.asar. Hay chay tools\setup-wechat-devtools.ps1 truoc.
  exit /b 1
)

rem Electron resolves the packaged app from resources\ next to the runtime.
rem Release archives can only contain the real resources\ directory (a junction
rem does not survive extraction), so recreate the junction on first launch.
rem Junctions do not require Administrator rights.
if not exist "%ROOT%\electron\resources" (
  if exist "%ROOT%\resources" (
    mklink /J "%ROOT%\electron\resources" "%ROOT%\resources" >nul 2>&1
  )
)

rem Same layout as the upstream launcher: everything the IDE writes goes to
rem one data directory so it stays portable.
if not defined WECHAT_DEVTOOLS_DATA_DIR set "WECHAT_DEVTOOLS_DATA_DIR=%LOCALAPPDATA%\wechat-devtools"
set "APPDATA=%WECHAT_DEVTOOLS_DATA_DIR%"
set "USERPROFILE=%WECHAT_DEVTOOLS_DATA_DIR%"
set "WECHAT_DEVTOOLS_DIR=%ROOT%\electron"
set "PATH=%ROOT%\bin;%ROOT%\electron;%PATH%"

if not exist "%WECHAT_DEVTOOLS_DATA_DIR%\app" mkdir "%WECHAT_DEVTOOLS_DATA_DIR%\app" 2>nul

rem Build timestamp comparison: clear the devtools caches after an upgrade.
set "STAMP=%ROOT%\resources\.build_time"
set "DEST=%WECHAT_DEVTOOLS_DATA_DIR%\app\.build_time"
if not exist "%STAMP%" goto :launch
if exist "%DEST%" (
  fc /b "%STAMP%" "%DEST%" >nul 2>&1
  if errorlevel 1 (
    copy /y "%STAMP%" "%DEST%" >nul 2>&1
    rmdir /s /q "%WECHAT_DEVTOOLS_DATA_DIR%\app\WeappCache" 2>nul
    rmdir /s /q "%WECHAT_DEVTOOLS_DATA_DIR%\app\WeappVendor" 2>nul
  )
) else (
  copy /y "%STAMP%" "%DEST%" >nul 2>&1
  rmdir /s /q "%WECHAT_DEVTOOLS_DATA_DIR%\app\WeappCache" 2>nul
  rmdir /s /q "%WECHAT_DEVTOOLS_DATA_DIR%\app\WeappVendor" 2>nul
)

:launch
if not exist "%WECHAT_DEVTOOLS_DATA_DIR%\app\.install_path" (
  > "%WECHAT_DEVTOOLS_DATA_DIR%\app\.install_path" echo %ROOT%
)

rem Upstream: exec electron --no-sandbox resources/app $@
rem The app path is kept for parity; Electron resolves the packaged app.asar
rem next to the executable before looking at it, and the IDE ignores it too.
set "LANG=zh_CN.UTF-8"
"%ELECTRON_EXE%" "%ROOT%\resources\app" %*
exit /b %ERRORLEVEL%
