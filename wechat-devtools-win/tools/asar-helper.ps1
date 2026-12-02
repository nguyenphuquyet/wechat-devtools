# tools/asar-helper.ps1
# Windows port of tools/asar-helper.sh
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('pack', 'unpack')]
    [string]$Type
)

. (Join-Path $PSScriptRoot 'common.ps1')

$root = Get-RootDir
$resources = Join-Path $root 'resources'

if (-not (Test-Path $resources)) {
    throw "resources directory not found: $resources"
}

Push-Location $resources
try {
    if ($Type -eq 'pack') {
        Write-Notice "打包 app.asar..."

        # Keep the exact unpack glob list of the upstream project. Binary files
        # and everything that needs to be spawnable from disk must stay outside
        # the asar archive.
        $unpack = '{**/bin/**,**/js/unpack/**,**/js/common/fileutils/unpack/**,**/js/common/cli/index.js,**/js/common/cli/skill-error-rules.js,**/js/common/cli/skill-index.js,**/js/common/cli/skill-outcome.js,**/js/common/cloud-functions-debugger-server/worker/node.js,**/js/common/miniprogram-builder/static/scripts/assetsCar/**,**/js/common/miniprogram-builder/static/scripts/checkXcodeEnv,**/js/common/miniprogram-builder/static/scripts/resignIpa,**/wechatide-skill/**,**/*.node,**/*.exe,**/*.dll,**/*.so,**/ios-deploy,**/node_modules/trash/lib/macos-trash,**/node_modules/skyline-addon/**,**/node_modules/wcc-exec/**,**/ripgrep/bin/**,package.json}'

        if (Test-Path 'app.asar') { Remove-Item -Force 'app.asar' }
        if (Test-Path 'app.asar.unpacked') { Remove-Item -Recurse -Force 'app.asar.unpacked' }
        Invoke-Asar -Arguments @('pack', 'app', 'app.asar', '--unpack', $unpack)

        if (Test-Path 'app') { Remove-Item -Recurse -Force 'app' }
    }
    elseif ($Type -eq 'unpack') {
        Write-Notice "解包 app.asar..."
        if (Test-Path 'app') { Remove-Item -Recurse -Force 'app' }
        Invoke-Asar -Arguments @('extract', 'app.asar', 'app')
        # asar extract materialises unpacked entries, so the external folder can
        # be dropped and rebuilt by `pack`.
        if (Test-Path 'app.asar') { Remove-Item -Force 'app.asar' }
        if (Test-Path 'app.asar.unpacked') { Remove-Item -Recurse -Force 'app.asar.unpacked' }
    }
} finally {
    Pop-Location
}
