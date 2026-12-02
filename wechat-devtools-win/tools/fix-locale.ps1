# tools/fix-locale.ps1
#
# Adds Vietnamese ("vi") to the IDE interface language list.
#
# The renderer keeps a flat en/zh dictionary in one of the hashed js/<hash>.js
# bundles. This step unpacks app.asar, adds js/vi-locale.js, registers "vi" in
# the locale service (found by content, not by hash), then packs again.
#
# Upstream has no equivalent step: the Linux port only ships the languages
# Tencent built in.
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$appDir = Join-Path $root 'resources\app'
$dict = Join-Path $root 'res\locale\vi.js'

if (-not (Test-Path $dict)) {
    throw "Vietnamese dictionary not found: $dict (run tools\build-vi-locale.js)"
}

& (Join-Path $PSScriptRoot 'asar-helper.ps1') unpack

try {
    Invoke-Node -Arguments @(
        (Join-Path $PSScriptRoot 'apply-vi-locale.js'),
        '--app', $appDir,
        '--dict', $dict
    )
} finally {
    & (Join-Path $PSScriptRoot 'asar-helper.ps1') pack
}
