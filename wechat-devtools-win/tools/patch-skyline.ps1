# tools/patch-skyline.ps1
# Windows port of tools/patch-skyline.sh
#
# skyline-linux ships Linux builds of skyline.node / sharedMemory.node and
# libflutter_engine.so. The official Windows package already contains the
# win32-x64 equivalents, so there is nothing to download or replace.
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$resources = Join-Path $root 'resources\app.asar.unpacked'
if (-not (Test-Path $resources)) {
    $resources = Join-Path $root 'resources\app'
}

$skyline = Join-Path $resources 'node_modules\skyline-addon\build\skyline.node'
if (Test-Path $skyline) {
    Write-Notice "保留官方 Skyline 原生模块 (win32-x64)"
} else {
    Write-Warn "未找到 skyline-addon，跳过 Skyline 补丁"
}
