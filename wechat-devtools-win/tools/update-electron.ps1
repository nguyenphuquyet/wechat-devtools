# tools/update-electron.ps1
# Windows port of tools/update-electron.sh
param(
    [switch]$Force
)

. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$url = Get-ConfigValue '--get-electron-url'
$fileName = Split-Path $url -Leaf
$localPath = Join-Path $root "cache\$fileName"

if (-not (Test-Path $localPath)) {
    Invoke-Download -Url $url -Destination $localPath -Name $fileName | Out-Null
}

$target = Join-Path $root 'electron'
if ($Force) { Remove-DirSafe $target }
if (-not (Test-Path $target)) { New-Item -ItemType Directory -Force -Path $target | Out-Null }

$exePath = Join-Path $target (Get-ElectronExeName)

if (-not (Test-Path $exePath) -and -not (Test-Path (Join-Path $target 'electron.exe'))) {
    Write-Notice "解压 Electron"
    Expand-Archive -Path $localPath -DestinationPath $target -Force
}

# The distribution is unpacked as electron.exe, but the runtime has to keep a
# name that is not "electron.exe" (see Confirm-ElectronExecutable).
$exePath = Confirm-ElectronExecutable
if (-not (Test-Path $exePath)) {
    throw "Electron 解压失败: $(Get-ElectronExeName) 不存在"
}

$resources = Join-Path $root 'resources'
if (Test-Path $resources) {
    Write-Notice "链接 resources -> electron\resources"
    New-Junction -Path (Join-Path $target 'resources') -Target $resources
}

Write-Success "electron 安装完毕"
