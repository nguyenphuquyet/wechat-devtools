# tools/setup-wechat-devtools.ps1
# Windows port of tools/setup-wechat-devtools.sh
#
# Usage / Cách dùng:
#   powershell -ExecutionPolicy Bypass -File tools\setup-wechat-devtools.ps1
#   powershell ... -SkipRebuild      # do not rebuild native modules / không build lại native module
#   powershell ... -Clean            # remove electron/ + resources/ and start over / xoá và cài lại từ đầu
#   powershell ... -Version 2.02.2609250
param(
    [switch]$SkipRebuild,
    [switch]$Clean,
    [string]$Version = ''
)

. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir

# Keep the build PATH clean: bin\node.cmd must never shadow the real node.exe
# used for the build. The runtime PATH is prepared by bin\wechat-devtools.cmd.
$env:PATH = "$root\tools;$env:PATH"
$env:WECHAT_DEVTOOLS_DATA_DIR = "$env:LOCALAPPDATA\wechat-devtools"

foreach ($command in @('node', 'npm', 'npx')) {
    if (-not (Resolve-Tool $command)) {
        Write-Fail "缺少构建依赖 $command，请安装 Node.js（推荐 22 LTS，含 npm/npx） / Thiếu $command, hãy cài Node.js (khuyến nghị 22 LTS, kèm npm/npx)"
        exit 1
    }
}

$nodeExe = Get-NodePath
Write-Notice "使用环境 Node.js / Node.js đang dùng: $nodeExe"
& $nodeExe --version
& npm --version

if ($Version) {
    Write-Notice "指定版本 / Phiên bản chỉ định: $Version"
    $config = Get-Content (Join-Path $root 'conf\config.json') -Raw | ConvertFrom-Json
    $config.devtools.version = $Version
    $config.devtools.template = $config.devtools.template -replace '\$\{version\}', $Version
    $config | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $root 'conf\config.json')
}

New-Item -ItemType Directory -Force -Path (Join-Path $root 'tmp') | Out-Null

if ($Clean) {
    Write-Notice "清理 electron / resources · Dọn electron / resources"
    Remove-DirSafe (Join-Path $root 'electron')
    Remove-DirSafe (Join-Path $root 'resources')
    Set-Step 'INSTALL_START'
}

# --- pipeline ---------------------------------------------------------------

if ((Get-CurrentStep) -eq 'INSTALL_START') {
    Remove-DirSafe (Join-Path $root 'electron')
    Remove-DirSafe (Join-Path $root 'resources')
    Set-Step 'INSTALL_NPM_CONFIG_SUCCESS'
}

if ((Get-CurrentStep) -eq 'INSTALL_NPM_CONFIG_SUCCESS') {
    Write-Notice "===== 安装 asar / node-gyp / 7z · Cài asar / node-gyp / 7z ====="
    Get-AsarPath | Out-Null
    Get-SevenZip | Out-Null
    Set-Step 'INSTALL_GYP_SUCCESS'
}

if ((Get-CurrentStep) -eq 'INSTALL_GYP_SUCCESS') {
    Write-Notice "========== Initializing electron · Khởi tạo electron =========="
    $electronExe = Confirm-ElectronExecutable
    if (Test-Path $electronExe) {
        Write-Success "electron安装完毕 · Đã cài electron"
    } else {
        & (Join-Path $PSScriptRoot 'update-electron.ps1')
    }
    Set-Step 'INSTALL_ELECTRON_SUCCESS'
}

if ((Get-CurrentStep) -eq 'INSTALL_ELECTRON_SUCCESS') {
    Write-Notice "========== Initializing wechat-devtools package · Khởi tạo gói wechat-devtools =========="
    $targetVersion = Get-ConfigValue '--get-devtools-version'
    Write-Notice "TARGET_VERSION / Phiên bản đích: $targetVersion"

    $manifest = Join-Path $root 'resources\app\package.json'
    $installed = $null
    if (Test-Path $manifest) {
        $installed = (& node -p "JSON.parse(require('fs').readFileSync(process.argv[1],'utf8')).version" $manifest)
    }
    if (-not (Test-Path (Join-Path $root 'resources\app.asar'))) {
        & (Join-Path $PSScriptRoot 'update-wechat-devtools.ps1')
    } elseif ($installed -ne $targetVersion) {
        & (Join-Path $PSScriptRoot 'update-wechat-devtools.ps1')
    }
    Set-Step 'INSTALL_WECHAT_SUCCESS'
}

if ((Get-CurrentStep) -eq 'INSTALL_WECHAT_SUCCESS') {
    Write-Notice "Patching wechat-devtools editor selection autocopy · Vá tự động copy khi bôi đen trong editor"
    Invoke-Node -Arguments @((Join-Path $PSScriptRoot 'fix-selection-copy-node.js'))
    Set-Step 'INSTALL_FIX_SUCCESS'
}

if ((Get-CurrentStep) -eq 'INSTALL_FIX_SUCCESS') {
    if ($SkipRebuild) {
        Write-Warn "跳过原生模块重编译 (-SkipRebuild) · Bỏ qua biên dịch lại native module (-SkipRebuild)"
    } else {
        Write-Notice "Rebuilding wechat-devtools node modules · Biên dịch lại node module của wechat-devtools"
        & (Join-Path $PSScriptRoot 'rebuild-node-modules.ps1')
    }
    Set-Step 'INSTALL_REBUILD_SUCCESS'
}

if ((Get-CurrentStep) -eq 'INSTALL_REBUILD_SUCCESS') {
    Write-Notice "Patching CLI supports · Vá hỗ trợ CLI"
    & (Join-Path $PSScriptRoot 'fix-cli.ps1')

    Write-Notice "Patching skill supports · Vá hỗ trợ skill"
    & (Join-Path $PSScriptRoot 'fix-skill.ps1')

    Write-Notice "Patching compiler supports · Vá hỗ trợ compiler"
    & (Join-Path $PSScriptRoot 'fix-compiler.ps1')

    Write-Notice "Patching data path · Vá đường dẫn dữ liệu"
    & (Join-Path $PSScriptRoot 'fix-data-path.ps1')

    # Adds the Vietnamese UI language (no upstream equivalent).
    Write-Notice "Patching Vietnamese locale · Vá ngôn ngữ tiếng Việt"
    & (Join-Path $PSScriptRoot 'fix-locale.ps1')

    # Must run after fix-data-path: unpacking app.asar rewrites
    # app.asar.unpacked\package.json from the archive payload.
    Write-Notice "Patching package name · Vá tên gói"
    Invoke-Node -Arguments @((Join-Path $PSScriptRoot 'fix-package-name.js'))

    Write-Notice "Patching Other · Vá các phần khác"
    & (Join-Path $PSScriptRoot 'fix-other.ps1')

    Write-Notice "Patch Skyline · Vá Skyline"
    & (Join-Path $PSScriptRoot 'patch-skyline.ps1')

    Clear-Step
}

Write-Success "微信开发者工具安装完毕 · Đã cài xong WeChat DevTools"
Write-Host ""
Write-Host "启动 / Chạy IDE : bin\wechat-devtools.cmd" -ForegroundColor Cyan
Write-Host "CLI              : bin\wechat-devtools-cli.cmd --help" -ForegroundColor Cyan
