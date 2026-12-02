# tools/fix-other.ps1
# Windows port of tools/fix-other.sh
#
# The upstream script downloads a Linux build of float-pigment (Skyline CSS
# engine, used by node-float-pigment-css). The official Windows package already
# ships the matching win32-x64 module, so nothing has to be replaced here.
# The remaining (commented out) patches of the shell script were dead code.
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$packageDir = Join-Path $root 'resources\app.asar.unpacked'
$tmpDir = Join-Path $root 'tmp'

$floatPigment = Join-Path $packageDir 'node_modules\node-float-pigment-css\float-pigment-css-for-nodejs.node'
if (Test-Path $floatPigment) {
    Write-Notice "保留官方 float-pigment (win32-x64) 二进制"
} else {
    Write-Warn "未找到 node-float-pigment-css 原生模块，Skyline 渲染可能不可用"
}

Set-Content -Path (Join-Path $packageDir '.build_time') -Value (Get-Timestamp) -NoNewline

Remove-DirSafe (Join-Path $tmpDir 'node_modules')
