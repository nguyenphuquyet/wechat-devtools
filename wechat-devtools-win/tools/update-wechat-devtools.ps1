# tools/update-wechat-devtools.ps1
# Windows port of tools/update-wechat-devtools.sh
param(
    [switch]$Force
)

. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$url = Get-ConfigValue '--get-devtools-url'
$version = Get-ConfigValue '--get-devtools-version'

$localPath = Join-Path $root "cache\wechat_devtools_${version}_x64.exe"
if (-not (Test-Path $localPath)) {
    Invoke-Download -Url $url -Destination $localPath -Name "wechat_devtools_${version}_x64.exe" | Out-Null
}

$sevenZip = Get-SevenZip
$extractPath = Join-Path $root 'tmp\extract'

Write-Notice "解压微信开发者工具 resources"
Remove-DirSafe $extractPath
New-Item -ItemType Directory -Force -Path $extractPath | Out-Null
Invoke-Native -FilePath $sevenZip -Arguments @(
    'x', $localPath, "-o$extractPath", 'resources', '-y'
)

$newResources = Join-Path $extractPath 'resources'
if (-not (Test-Path (Join-Path $newResources 'app.asar'))) {
    throw "解压后未找到 resources\app.asar"
}

$resources = Join-Path $root 'resources'
if (Test-Path $resources) { Remove-DirSafe $resources }
Move-Item -Path $newResources -Destination $resources
Remove-DirSafe $extractPath

# chmod -R 755 is a no-op on Windows, but normalize the read-only flag so
# later patches can rewrite files extracted from the installer.
Get-ChildItem -Path $resources -Recurse -Force -File | ForEach-Object {
    if ($_.Attributes -band [IO.FileAttributes]::ReadOnly) {
        $_.Attributes = $_.Attributes -bxor [IO.FileAttributes]::ReadOnly
    }
}

$electronResources = Join-Path $root 'electron\resources'
if (Test-Path (Get-ElectronExePath)) {
    New-Junction -Path $electronResources -Target $resources
}

# Record the build time so the launcher can invalidate caches after upgrades.
Set-Content -Path (Join-Path $resources '.build_time') -Value (Get-Timestamp) -NoNewline

Write-Success "wechat-devtools resources 安装完毕"
