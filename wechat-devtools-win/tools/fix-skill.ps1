# tools/fix-skill.ps1
# Windows port of tools/fix-skill.sh
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$packageDir = Join-Path $root 'resources\app.asar.unpacked'
$patchHelper = Join-Path $PSScriptRoot 'patch-file.js'

$appendTarget = Join-Path $packageDir 'wechatide-skill\skills\installer\scripts\install-root.mjs'
$appendPatch = Join-Path $root 'res\scripts\skills\install-root.js'
$prependTarget = Join-Path $packageDir 'js\common\cli\skill-index.js'
$prependPatch = Join-Path $root 'res\scripts\skills\skill-index.js'

$apply = {
    param([string]$Mode, [string]$Target, [string]$Patch)

    if (-not (Test-Path $Target)) { throw "$Target does not exist" }
    if (-not (Test-Path $Patch)) { throw "$Patch does not exist" }
    Invoke-Node -Arguments @($patchHelper, "--$Mode", $Target, $Patch)
}

& $apply 'append' $appendTarget $appendPatch
& $apply 'prepend' $prependTarget $prependPatch
