# tools/fix-compiler.ps1
# Windows port of tools/fix-compiler.sh
#
# On Linux the official wcc.exe/wcsc.exe are Windows binaries, so the upstream
# project replaces them with wx-compiler ELF builds. On Windows the official
# compilers are native and already work, therefore no replacement happens here.
# The webview touch-focus patch is applied by the upstream project from this
# script, but its runtime code is guarded by `process.platform !== "linux"`,
# so it is a no-op on Windows as well.
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$packageDir = Join-Path $root 'resources\app.asar.unpacked'
$wcc = Join-Path $packageDir 'node_modules\wcc-exec\wcc.exe'
$wcsc = Join-Path $packageDir 'node_modules\wcc-exec\wcsc.exe'

if ((Test-Path $wcc) -and (Test-Path $wcsc)) {
    Write-Notice "使用官方 wcc.exe / wcsc.exe（Windows 原生），跳过 wx-compiler 替换"
} else {
    Write-Warn "未找到官方 wcc.exe/wcsc.exe，请检查 resources\app.asar.unpacked\node_modules\wcc-exec"
}

Write-Notice "webview touch focus 补丁在 Windows 下为 no-op（源码内含 process.platform 守卫）"
