# tools/fix-core.ps1
# Windows port of tools/fix-core.sh (legacy NW.js layout: package.nw/core.wxvpkg)
#
# Current WeChat DevTools releases ship resources\app.asar instead of
# package.nw, so this script is a no-op unless a legacy payload is present.
# It is kept for 1:1 parity with the upstream pipeline.
. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$packageNw = Join-Path $root 'package.nw'
$corePackage = Join-Path $packageNw 'core.wxvpkg'

if (-not (Test-Path $corePackage)) {
    Write-Notice "未找到 package.nw\core.wxvpkg，跳过 fix-core（当前版本使用 app.asar）"
    return
}

$tmpDir = Join-Path $root 'tmp\core'
if (Test-Path $tmpDir) { Remove-DirSafe $tmpDir }
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
$unpacked = Join-Path $tmpDir 'core.wxvpkg'

$node = Get-NodePath
Write-Notice "Fix Core"
Invoke-Native -FilePath $node -Arguments @(
    (Join-Path $PSScriptRoot 'wxvpkg_unpack.js'), $corePackage, $unpacked
)

# Give the IDE one more second before triggering launch (upstream patch).
$launchFiles = Get-ChildItem -Path $tmpDir -Recurse -File -Filter *.js |
    Where-Object { (Get-Content $_.FullName -Raw) -match '"launch"\);\(' }
if ($launchFiles) {
    foreach ($file in $launchFiles) {
        $text = Get-Content $file.FullName -Raw
        $text = $text -replace '"launch"\);\(', '"launch");await (new Promise((resolve) => setTimeout(resolve, 1000)));('
        Set-Content -Path $file.FullName -Value $text -NoNewline
    }
} else {
    Write-Warn "Launch 触发位置未找到"
}

# The upstream build rewrites the "Windows" env string to "Linux" and drops a
# build timestamp. On Windows the runtime keeps reporting Windows.
Set-Content -Path (Join-Path $packageNw '.build_time') -Value (Get-Timestamp) -NoNewline

Write-Notice "pack"
Invoke-Native -FilePath $node -Arguments @(
    (Join-Path $PSScriptRoot 'wxvpkg_pack.js'), $unpacked, $corePackage
)
Remove-DirSafe $unpacked
