# tools/fix-data-path.ps1
# Windows port of tools/fix-data-path.sh
#
# Redirects the app data directory to <userData>\app by prepending
# res/scripts/electron_main.js to the Electron main process entry point.
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$packageDir = Join-Path $root 'resources\app'

& (Join-Path $PSScriptRoot 'asar-helper.ps1') unpack

$mainEntry = Join-Path $packageDir 'js\electron\main.js'
$patch = Join-Path $root 'res\scripts\electron_main.js'

try {
    if (-not (Test-Path $mainEntry)) {
        throw "$mainEntry does not exist"
    }
    Invoke-Node -Arguments @(
        (Join-Path $PSScriptRoot 'patch-file.js'), '--prepend', $mainEntry, $patch
    )
} finally {
    & (Join-Path $PSScriptRoot 'asar-helper.ps1') pack
}
