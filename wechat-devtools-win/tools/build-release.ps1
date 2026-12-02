# tools/build-release.ps1
# Windows counterpart of tools/build-release.sh / build-tar.sh
#
# Produces tmp\build\WeChat_Dev_Tools_<version>_<arch>_windows.7z
# Usage:
#   tools\build-release.ps1 [-Version v2.02.2609250] [-Arch x64] [-Format 7z|zip]
param(
    [string]$Version = 'continuous',
    [string]$Arch = 'x64',
    [ValidateSet('7z', 'zip')]
    [string]$Format = '7z'
)

. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$sevenZip = Get-SevenZip

# setup packs resources\app into app.asar and deletes the directory, so the
# version manifest is normally only available in the unpacked part of the
# archive. Keep the plain path as a fallback for an interrupted pipeline.
$manifest = Join-Path $root 'resources\app\package.json'
if (-not (Test-Path $manifest)) {
    $manifest = Join-Path $root 'resources\app.asar.unpacked\package.json'
}
if (-not (Test-Path $manifest)) {
    throw "resources\app.asar.unpacked\package.json not found; run setup first"
}
if (-not (Test-Path (Join-Path $root 'resources\app.asar'))) {
    throw "resources\app.asar not found; run setup first"
}

$devtoolsVersion = (& (Get-NodePath) -p "JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')).version" $manifest)
if ($LASTEXITCODE -ne 0 -or -not $devtoolsVersion) { throw "cannot read devtools version" }

if ($Version -eq 'continuous' -or -not $Version) {
    $Version = "v$devtoolsVersion-continuous"
}
$inputVersion = ($Version -replace '^v', '') -replace '-.*$', ''
if ($inputVersion -ne $devtoolsVersion) {
    throw "版本不匹配: 参数 $Version / 已安装 $devtoolsVersion"
}

$packageName = "WeChat_Dev_Tools_${Version}_${Arch}_windows"
$buildRoot = Join-Path $root 'tmp\release'
$buildDir = Join-Path $buildRoot $packageName
$storeDir = Join-Path $root 'tmp\build'

Remove-DirSafe $buildDir
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
New-Item -ItemType Directory -Force -Path $storeDir | Out-Null

foreach ($dir in @('bin', 'res', 'tools', 'conf')) {
    Write-Notice "COPY $dir"
    Copy-Item -Path (Join-Path $root $dir) -Destination (Join-Path $buildDir $dir) -Recurse -Force
}

Write-Notice "COPY electron"
$electronDst = Join-Path $buildDir 'electron'
New-Item -ItemType Directory -Force -Path $electronDst | Out-Null
Get-ChildItem (Join-Path $root 'electron') -Force | Where-Object {
    $_.Name -ne 'resources'
} | ForEach-Object {
    Copy-Item -Path $_.FullName -Destination $electronDst -Recurse -Force
}

Write-Notice "COPY resources"
Copy-Item -Path (Join-Path $root 'resources') -Destination (Join-Path $buildDir 'resources') -Recurse -Force

Copy-Item -Path (Join-Path $root 'license.md') -Destination $buildDir -Force
Remove-DirSafe (Join-Path $buildDir 'cache')
Remove-DirSafe (Join-Path $buildDir 'tmp')

$output = Join-Path $storeDir "$packageName.$Format"
if (Test-Path $output) { Remove-Item -Force $output }
Write-Notice "MAKE $Format"
Invoke-Native -FilePath $sevenZip -Arguments @(
    'a', "-t$Format", '-mx=5', $output, ".\$packageName"
) -WorkDir $buildRoot

Remove-DirSafe $buildDir
Write-Success "生成: $output"
