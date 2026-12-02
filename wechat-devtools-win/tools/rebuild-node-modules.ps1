# tools/rebuild-node-modules.ps1
# Windows port of tools/rebuild-node-modules.sh
#
# The official package ships win32-x64 MSVC binaries, but they are built for the
# ABI of the runtime Tencent bundles. When the app is started with the stock
# Electron from conf/config.json we rebuild them against Electron headers so the
# native modules match.
#
# Requires: Visual Studio Build Tools (MSVC) + Python 3. When no toolchain is
# found the step warns and is skipped, which is enough for the common case where
# the shipped ABI happens to match.
param(
    [switch]$Strict
)

. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$packageDir = Join-Path $root 'resources\app'
$tmpRoot = Join-Path $root 'tmp'
$modulesRoot = Join-Path $tmpRoot 'node_modules'
$gypDir = Join-Path $root 'cache\.gyp'

$arch = Get-ConfigValue '--get-arch'
$nodeVersion = Get-ConfigValue '--get-node-version'
$electronVersion = Get-ConfigValue '--get-electron-version'

function Find-Msvc {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path $vswhere)) { return $null }
    $install = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $install) { return $null }
    return ($install | Select-Object -First 1)
}

$msvc = Find-Msvc
$python = Resolve-Tool 'python.exe' @(
    "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
    "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe"
)

if (-not $msvc -or -not $python) {
    Write-Warn "未找到 MSVC (Visual Studio Build Tools) 或 Python 3，跳过原生模块重编译"
    Write-Warn "保留官方 win32-x64 二进制；如遇 NODE_MODULE_VERSION 不匹配，请安装 VS Build Tools 后重跑:"
    Write-Warn "  tools\rebuild-node-modules.ps1"
    return
}

Write-Notice "MSVC: $msvc"
Write-Notice "Python: $python"
Write-Notice "node ABI: v$nodeVersion / electron: v$electronVersion / arch: $arch"

$node = Get-NodePath
$nodeGyp = Join-Path $root 'cache\vendor\node_modules\node-gyp\bin\node-gyp.js'
if (-not (Test-Path $nodeGyp)) {
    Write-Notice "安装 node-gyp@11"
    $npm = Resolve-Tool 'npm.cmd'
    if (-not $npm) { throw "缺少构建依赖 npm" }
    Invoke-Native -FilePath $npm -Arguments @(
        'install', 'node-gyp@11', '--prefix', (Join-Path $root 'cache\vendor'), '--no-audit', '--no-fund'
    )
}
if (-not (Test-Path $nodeGyp)) { throw "node-gyp install failed" }

& (Join-Path $PSScriptRoot 'asar-helper.ps1') unpack

New-Item -ItemType Directory -Force -Path $gypDir | Out-Null

# --- helper: run node-gyp in a module directory -----------------------------
function Invoke-Gyp {
    param(
        [Parameter(Mandatory = $true)][string]$ModuleDir,
        [Parameter(Mandatory = $true)][string]$TargetKind, # node | electron
        [switch]$NoBuild
    )

    $target = if ($TargetKind -eq 'electron') { $electronVersion } else { "v$nodeVersion" }
    $devDir = Join-Path $gypDir $TargetKind
    New-Item -ItemType Directory -Force -Path $devDir | Out-Null

    $common = @(
        $nodeGyp, 'configure',
        "--target=$target",
        "--arch=$arch",
        "--devdir=$devDir",
        '--openssl_fips='
    )
    if ($TargetKind -eq 'electron') {
        $common += '--dist-url=https://electronjs.org/headers'
    }

    $oldHome = $env:HOME
    $oldProfile = $env:USERPROFILE
    try {
        $env:HOME = $devDir
        $env:USERPROFILE = $devDir
        Invoke-Native -FilePath $node -Arguments $common -WorkDir $ModuleDir
        if (-not $NoBuild) {
            Invoke-Native -FilePath $node -Arguments @($nodeGyp, 'build') -WorkDir $ModuleDir
        }
    } finally {
        $env:HOME = $oldHome
        $env:USERPROFILE = $oldProfile
    }
}

$failures = New-Object System.Collections.Generic.List[string]

function Build-Module {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$TargetKind,
        [string]$Dir = $null
    )
    if (-not $Dir) { $Dir = Join-Path $modulesRoot $Name }
    Write-Notice "Build $Name ($TargetKind)"
    try {
        Invoke-Gyp -ModuleDir $Dir -TargetKind $TargetKind
    } catch {
        Write-Fail "${Name}: $($_.Exception.Message)"
        $failures.Add($Name)
        if ($Strict) { throw }
    }
}

# --- install module sources --------------------------------------------------
Remove-DirSafe $modulesRoot
New-Item -ItemType Directory -Force -Path $modulesRoot | Out-Null

$npm = Resolve-Tool 'npm.cmd'
if (-not $npm) { throw "缺少构建依赖 npm" }

$modulePackages = @(
    'extract-file-icon',
    'native-keymap',
    'node-pty@1.0.0',
    'native-watchdog',
    '@vscode/spdlog@0.13.11',
    'nodegit@0.28.0-alpha.36',
    '@vscode/sqlite3'
)

# @swc/core ships napi bindings per platform; the win32-x64-msvc package has to
# be present for the Electron runtime as well.
$swcCoreDir = Join-Path $packageDir 'node_modules\@swc\core'
$swcTriple = $null
if (Test-Path $swcCoreDir) {
    $swcTriple = switch ($arch) {
        'arm64' { 'win32-arm64-msvc' }
        default { 'win32-x64-msvc' }
    }
    $swcVersion = & $node -p "require('$($swcCoreDir -replace '\\','/')/package.json').version"
    if ($LASTEXITCODE -eq 0 -and $swcVersion) {
        $modulePackages += "@swc/core-$swcTriple@$swcVersion"
    }
}

Write-Notice "安装待重编译模块"
Invoke-Native -FilePath $npm -Arguments (@(
    'install'
) + $modulePackages + @(
    '--ignore-scripts',
    '--no-audit',
    '--no-fund',
    '--registry=https://registry.npmmirror.com',
    '--nodegit_binary_host_mirror=https://npmmirror.com/mirrors/nodegit/v0.28.0-alpha.36/'
)) -WorkDir $modulesRoot

# --- build -------------------------------------------------------------------
$env:JOBS = [string][Environment]::ProcessorCount
Build-Module -Name 'nodegit' -TargetKind 'electron'
Build-Module -Name 'extract-file-icon' -TargetKind 'node'
Build-Module -Name 'native-keymap' -TargetKind 'node'
Build-Module -Name 'node-pty' -TargetKind 'electron'
Build-Module -Name 'native-watchdog' -TargetKind 'node'
Build-Module -Name '@vscode\spdlog' -TargetKind 'electron' -Dir (Join-Path $modulesRoot '@vscode\spdlog')
Build-Module -Name '@vscode\sqlite3' -TargetKind 'electron' -Dir (Join-Path $modulesRoot '@vscode\sqlite3')

# --- strip build leftovers ---------------------------------------------------
foreach ($pattern in @('.deps', 'obj.target')) {
    Get-ChildItem -Path $modulesRoot -Recurse -Force -Directory -Filter $pattern -ErrorAction SilentlyContinue |
        ForEach-Object { Remove-Item -Recurse -Force $_.FullName }
}
Get-ChildItem -Path $modulesRoot -Recurse -Force -File -Include *.a, *.lib, *..mk -ErrorAction SilentlyContinue |
    ForEach-Object { Remove-Item -Force $_.FullName }

# --- copy native bindings back into the app ----------------------------------
if ($swcTriple) {
    $swcPkgDir = Join-Path $modulesRoot "@swc\core-$swcTriple"
    $swcNode = Join-Path $swcPkgDir "swc.$swcTriple.node"
    if (Test-Path $swcNode) {
        Copy-Item -Force $swcNode (Join-Path $swcCoreDir "swc.$swcTriple.node")
    }
    Remove-DirSafe $swcPkgDir
}

Write-Notice "回写 .node 文件"
$baseLength = $modulesRoot.Length + 1
Get-ChildItem -Path $modulesRoot -Recurse -Force -File -Filter *.node | ForEach-Object {
    $relative = $_.FullName.Substring($baseLength)
    $destination = Join-Path (Join-Path $packageDir 'node_modules') $relative
    $destinationDir = Split-Path $destination -Parent
    if ($destinationDir) { New-Item -ItemType Directory -Force -Path $destinationDir | Out-Null }
    Copy-Item -Force $_.FullName $destination
}

Remove-DirSafe $modulesRoot
& (Join-Path $PSScriptRoot 'asar-helper.ps1') pack

if ($failures.Count -gt 0) {
    Write-Warn "以下模块重编译失败，已保留官方二进制: $($failures -join ', ')"
} else {
    Write-Success "原生模块重编译完成"
}
