# tools/fix-cli.ps1
# Windows port of tools/fix-cli.sh
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$packageDir = Join-Path $root 'resources\app.asar.unpacked'
$target = Join-Path $packageDir 'js\common\cli\index.js'
$patch = Join-Path $root 'res\scripts\win\cli.js'

if (-not (Test-Path $target)) {
    throw "$target does not exist"
}

Invoke-Node -Arguments @(
    (Join-Path $PSScriptRoot 'patch-file.js'), '--prepend', $target, $patch
)
