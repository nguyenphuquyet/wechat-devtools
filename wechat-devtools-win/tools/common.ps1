# tools/common.ps1
# Shared helpers for the Windows port of wechat-web-devtools-linux.
# Requires Windows PowerShell 5.1+ (no PS7-only syntax).

$ErrorActionPreference = 'Stop'

# Console output should stay readable for the Chinese and Vietnamese messages on
# Windows PowerShell 5.1 (the default code page would mangle them).
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$script:RootDir = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$script:ConfigPath = Join-Path $script:RootDir 'conf\config.json'

# The official package ships a renamed Electron runtime (_______.exe), and the
# bundled code decides between production and development behaviour with
#
#   const _isWinDev = !!process.execPath.match('electron.exe')
#
# (isDev() in js/<hash>.js). A runtime still called electron.exe is therefore
# treated as a dev build: js/libs is resolved relative to the parent of
# app.asar instead of inside it, which makes the main process fail before it
# ever opens the entrance window. Ship the runtime under a stable, non-dev
# name, the same way the upstream Linux build runs a binary called "electron".
$script:ElectronExeName = 'wechat-devtools.exe'

function Get-RootDir { return $script:RootDir }

function Get-ElectronExeName { return $script:ElectronExeName }

function Get-ElectronExePath {
    return (Join-Path $script:RootDir "electron\$script:ElectronExeName")
}

# Renames electron.exe to the production name once the distribution has been
# unpacked. Idempotent, and safe to call before every pipeline step.
function Confirm-ElectronExecutable {
    $dir = Join-Path $script:RootDir 'electron'
    $renamed = Join-Path $dir $script:ElectronExeName
    $original = Join-Path $dir 'electron.exe'

    if ((Test-Path $original) -and -not (Test-Path $renamed)) {
        Rename-Item -Path $original -NewName $script:ElectronExeName
    }
    elseif ((Test-Path $original) -and (Test-Path $renamed)) {
        # Leftover from an older install layout.
        Remove-Item -Force $original
    }
    return $renamed
}

function Write-Notice([string]$Message) {
    Write-Host " $Message " -ForegroundColor Cyan
}

function Write-Success([string]$Message) {
    Write-Host " 成功 thành công $Message " -ForegroundColor Green
}

function Write-Fail([string]$Message) {
    Write-Host " 失败 thất bại $Message " -ForegroundColor Red
}

function Write-Warn([string]$Message) {
    Write-Host " 警告 cảnh báo $Message " -ForegroundColor Yellow
}

# Runs a native command, throws with a readable message when it exits non-zero.
function Invoke-Native {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$Arguments = @(),
        [string]$WorkDir
    )
    $push = $false
    if ($WorkDir) { Push-Location $WorkDir; $push = $true }
    $prevEap = $ErrorActionPreference
    # Windows PowerShell 5.1 turns a native command's stderr into an error
    # record; with $ErrorActionPreference = 'Stop' that aborts the pipeline.
    # Merge both streams and print them instead, then rely on the exit code.
    $ErrorActionPreference = 'Continue'
    try {
        Write-Host "> $FilePath $($Arguments -join ' ')" -ForegroundColor DarkGray
        & $FilePath @Arguments 2>&1 | ForEach-Object { Write-Host $_ }
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
        if ($push) { Pop-Location }
    }
    if ($code -ne 0) {
        throw "$FilePath exited with code $code"
    }
}

function Resolve-Tool([string]$Name, [string[]]$Candidates = @()) {
    foreach ($candidate in $Candidates) {
        if ($candidate -and (Test-Path $candidate)) { return (Resolve-Path $candidate).Path }
    }
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Get-NodePath {
    # Must be the real node.exe: bin\node.cmd is the Electron-based runtime and
    # would fail before electron has been installed.
    $node = Resolve-Tool 'node.exe'
    if (-not $node) { throw "缺少构建依赖 node，请安装 Node.js（推荐 22 LTS）" }
    return $node
}

function Invoke-Node {
    param([string[]]$Arguments = @(), [string]$WorkDir)
    Invoke-Native -FilePath (Get-NodePath) -Arguments $Arguments -WorkDir $WorkDir
}

# Returns the value printed by tools/parse-config.js.
function Get-ConfigValue([string]$Option) {
    $node = Get-NodePath
    $value = & $node (Join-Path $script:RootDir 'tools\parse-config.js') $Option 2>$null
    if ($LASTEXITCODE -ne 0) { throw "parse-config.js $Option failed" }
    return ($value | Out-String).Trim()
}

# curl.exe ships with Windows 10 1803+ and supports resuming. Fall back to
# Invoke-WebRequest when it is missing.
function Invoke-Download {
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$Destination,
        [string]$Name
    )
    if (-not $Name) { $Name = Split-Path $Destination -Leaf }
    $destDir = Split-Path $Destination -Parent
    if ($destDir) { New-Item -ItemType Directory -Force -Path $destDir | Out-Null }

    if (Test-Path $Destination) {
        Write-Notice "已缓存 $Name"
        return $Destination
    }

    $tmp = "$Destination.tmp"
    $curl = Resolve-Tool 'curl.exe' @("$env:SystemRoot\System32\curl.exe")
    if ($curl) {
        Write-Notice "下载 $Name"
        & $curl -L --fail --retry 3 --retry-delay 2 -C - -o $tmp $Url
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $tmp)) {
            throw "下载失败: $Url"
        }
    } else {
        Write-Notice "下载 $Name (Invoke-WebRequest)"
        $oldProgress = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try {
            Invoke-WebRequest -Uri $Url -OutFile $tmp -UseBasicParsing
        } finally {
            $ProgressPreference = $oldProgress
        }
    }
    Move-Item -Force $tmp $Destination
    return $Destination
}

# 7-Zip: the standalone 7za.exe from the "extra" package cannot read NSIS
# installers, so we deploy the full 7z.exe + 7z.dll by doing an administrative
# extraction of the MSI. No installer and no admin rights are required.
function Get-SevenZip {
    $cached = Join-Path $script:RootDir 'cache\7z\7z.exe'
    if (Test-Path $cached) { return $cached }

    $fromPath = Resolve-Tool '7z.exe'
    if ($fromPath) {
        # Only accept a full build (7z.dll next to it / NSIS support).
        return $fromPath
    }

    $msi = Join-Path $script:RootDir 'cache\7z.msi'
    Invoke-Download -Url (Get-ConfigValue '--get-sevenzip-full') -Destination $msi -Name '7z.msi' | Out-Null

    $target = Join-Path $script:RootDir 'cache\7z'
    if (Test-Path $target) { Remove-Item -Recurse -Force $target }
    New-Item -ItemType Directory -Force -Path $target | Out-Null

    $adminTarget = Join-Path $script:RootDir 'cache\7z-msi'
    if (Test-Path $adminTarget) { Remove-Item -Recurse -Force $adminTarget }
    New-Item -ItemType Directory -Force -Path $adminTarget | Out-Null

    Write-Notice "展开 7-Zip MSI"
    $p = Start-Process -FilePath 'msiexec.exe' -ArgumentList @(
        '/a', "`"$msi`"", '/qn', "TARGETDIR=`"$adminTarget`""
    ) -Wait -PassThru
    if ($p.ExitCode -ne 0) { throw "msiexec /a failed with code $($p.ExitCode)" }

    $src = Join-Path $adminTarget 'Files\7-Zip'
    if (-not (Test-Path $src)) { throw "7-Zip files not found after MSI extraction" }
    Copy-Item "$src\*" $target -Recurse -Force
    Remove-Item -Recurse -Force $adminTarget

    if (-not (Test-Path $cached)) { throw "7z.exe bootstrap failed" }
    return $cached
}

# asar CLI used by asar-helper. Installed under cache/vendor so the machine is
# not polluted by a global npm install.
function Get-AsarPath {
    $asar = Join-Path $script:RootDir 'cache\vendor\node_modules\asar\bin\asar.js'
    if (Test-Path $asar) { return $asar }
    Write-Notice "安装 asar"
    $npm = Resolve-Tool 'npm.cmd'
    if (-not $npm) { throw "缺少构建依赖 npm" }
    Invoke-Native -FilePath $npm -Arguments @(
        'install', 'asar@3.2.0', '--prefix', (Join-Path $script:RootDir 'cache\vendor'), '--no-audit', '--no-fund'
    )
    if (-not (Test-Path $asar)) { throw "asar install failed" }
    return $asar
}

function Invoke-Asar {
    param([string[]]$Arguments = @())
    $node = Get-NodePath
    $asar = Get-AsarPath
    Invoke-Native -FilePath $node -Arguments (@($asar) + $Arguments)
}

# Removes a directory that may be a junction without following the link.
function Remove-DirSafe([string]$Path) {
    if (-not (Test-Path $Path)) { return }
    $item = Get-Item $Path -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        # Delete the reparse point only (cmd rmdir does not follow junctions).
        & cmd.exe /c rmdir "`"$Path`"" | Out-Null
        return
    }
    Remove-Item -Recurse -Force $Path
}

function New-Junction {
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Target)
    Remove-DirSafe $Path
    New-Item -ItemType Junction -Path $Path -Target $Target | Out-Null
}

function Get-Timestamp {
    return [DateTimeOffset]::UtcNow.ToUnixTimeSeconds().ToString()
}

# --- step state (mirrors tools/step.sh) -------------------------------------

$script:Steps = @(
    'INSTALL_START',
    'INSTALL_NPM_CONFIG_SUCCESS',
    'INSTALL_GYP_SUCCESS',
    'INSTALL_ELECTRON_SUCCESS',
    'INSTALL_WECHAT_SUCCESS',
    'INSTALL_FIX_SUCCESS',
    'INSTALL_REBUILD_SUCCESS'
)

function Get-StepFile { return (Join-Path $script:RootDir 'tmp\.step') }

function Get-CurrentStep {
    $file = Get-StepFile
    if (Test-Path $file) {
        $value = (Get-Content $file -Raw).Trim()
        if ($value) { return $value }
    }
    return 'INSTALL_START'
}

function Set-Step([string]$Step) {
    Write-Host " 步骤切换 -> $Step " -ForegroundColor Green
    $dir = Join-Path $script:RootDir 'tmp'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    Set-Content -Path (Get-StepFile) -Value $Step -NoNewline
}

function Clear-Step {
    $file = Get-StepFile
    if (Test-Path $file) { Set-Content -Path $file -Value '' -NoNewline }
}

# True when the pipeline still has to execute $Step or anything after it.
function Test-StepDue([string]$Step) {
    $current = Get-CurrentStep
    $indexCurrent = [Array]::IndexOf($script:Steps, $current)
    $indexWanted = [Array]::IndexOf($script:Steps, $Step)
    if ($indexCurrent -lt 0) { $indexCurrent = 0 }
    return ($indexWanted -ge $indexCurrent)
}
