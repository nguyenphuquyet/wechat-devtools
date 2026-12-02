# tools/install-shortcut.ps1
# Windows counterpart of tools/install-desktop-icon-*.sh: creates a Start Menu
# shortcut and a desktop shortcut for bin\wechat-devtools.cmd.
param(
    [switch]$NoDesktop
)

. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$launcher = Join-Path $root 'bin\wechat-devtools.cmd'
if (-not (Test-Path $launcher)) { throw "$launcher not found" }

$icon = Join-Path $root 'electron\wechat-devtools.exe'
if (-not (Test-Path $icon)) { $icon = "$env:SystemRoot\System32\shell32.dll" }

$shell = New-Object -ComObject WScript.Shell

function New-Shortcut([string]$Path) {
    $dir = Split-Path $Path -Parent
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $shortcut = $shell.CreateShortcut($Path)
    $shortcut.TargetPath = $launcher
    $shortcut.WorkingDirectory = $root
    $shortcut.IconLocation = "$icon,0"
    $shortcut.Description = '微信开发者工具 (Windows port)'
    $shortcut.Save()
    Write-Success "已创建: $Path"
}

$startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
New-Shortcut (Join-Path $startMenu '微信开发者工具.lnk')

if (-not $NoDesktop) {
    $desktop = [Environment]::GetFolderPath('Desktop')
    New-Shortcut (Join-Path $desktop '微信开发者工具.lnk')
}
