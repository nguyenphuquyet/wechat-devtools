# 移植记录：Linux → Windows

上游仓库：`msojocs/wechat-web-devtools-linux`（分支 `electron`）。
本目录为 1:1 Windows 原生移植，保留原始文件布局、步骤名与补丁顺序。

## 1. 上游到底做了什么

上游不是重写微信开发者工具，而是"官方 Windows 安装包 + 自建 Linux 运行时"的再打包流水线：

1. 从 `conf/config.json` 读取官方 `wechat_devtools_<version>_win32_x64.exe`（NSIS 安装包）。
2. `7z x ... resources` 只抽出 `resources/`（`app.asar` + `app.asar.unpacked`）。
3. 下载 Electron 的 **Linux** 构建，删除自带 `resources/`，软链到真实 `resources/`。
4. 解包 `app.asar`，把 Windows-only 原生模块删掉，用 node-gyp 交叉/本机重编译，替换 ripgrep、`wcc/wcsc`、Skyline、float-pigment。
5. 给主进程/CLI/数据路径打 JS 补丁，用相同 unpack 列表重新打包 `app.asar`。
6. 用 bash 包装器设置 `APPDATA`/`USERPROFILE`/`XDG_CONFIG_HOME` 后启动 Electron。

因此第 3–5 步里有大量代码是"为了在 Linux 上冒充 Windows"，在 Windows 上直接把结果做回原生即可。

## 2. 逐脚本对照

| 上游文件 | 移植文件 | 说明 |
|---|---|---|
| `tools/setup-wechat-devtools.sh` | `tools/setup-wechat-devtools.ps1` | 步骤机 + `tmp\.step` 断点续跑，步骤名不变 |
| `tools/step.sh` | `tools/common.ps1` (`Get/Set/Clear-Step`) | |
| `tools/error-handler.sh` | `tools/common.ps1` (`Invoke-Native` + `$ErrorActionPreference='Stop'`) | 原生命令失败即抛错 |
| `tools/update-electron.sh` | `tools/update-electron.ps1` | `unzip` → `Expand-Archive`，`ln -sr` → Junction |
| `tools/update-wechat-devtools.sh` | `tools/update-wechat-devtools.ps1` | `7z x` 抽取 `resources`，写入 `.build_time` |
| `tools/asar-helper.sh` | `tools/asar-helper.ps1` | unpack glob 列表逐字保留 |
| `tools/rebuild-node-modules.sh` | `tools/rebuild-node-modules.ps1` | MSVC + Python 可用时重编译；否则保留官方二进制并警告 |
| `tools/fix-package-name.js` | 原样复制 | |
| `tools/fix-selection-copy-node.js` | 重写 | `~/.config` → `%WECHAT_DEVTOOLS_DATA_DIR%\app\Default` |
| `tools/fix-cli.sh` | `tools/fix-cli.ps1` | 补丁文件换成 `res/scripts/win/cli.js` |
| `tools/fix-skill.sh` | `tools/fix-skill.ps1` | prepend/append 各一次 |
| `tools/fix-compiler.sh` | `tools/fix-compiler.ps1` | Windows 保留官方 `wcc.exe/wcsc.exe` |
| `tools/fix-data-path.sh` | `tools/fix-data-path.ps1` | 原样应用 `electron_main.js` |
| `tools/fix-other.sh` | `tools/fix-other.ps1` | 保留官方 float-pigment |
| `tools/patch-skyline.sh` | `tools/patch-skyline.ps1` | 保留官方 Skyline |
| `tools/fix-core.sh` | `tools/fix-core.ps1` | 仅 legacy `package.nw` 存在时执行 |
| `tools/wxvpkg_{un,}pack.js` | 原样复制 | |
| `tools/fix-webview-touch-focus.js` | 原样复制 | 运行时自带 `process.platform !== "linux"` 守卫 |
| `bin/wechat-devtools` | `bin/wechat-devtools.cmd` | 数据目录、缓存失效、`.install_path` |
| `bin/wechat-devtools-cli` | `bin/wechat-devtools-cli.cmd` | |
| `bin/wechatide` | `bin/wechatide.cmd` | |
| `bin/node` | `bin/node.cmd` | `ELECTRON_RUN_AS_NODE=1` + 同一段 bootstrap JS |
| `res/scripts/*` | 原样复制 | `cli.js` 额外提供 Windows 版 `res/scripts/win/cli.js` |
| `tools/build-release.sh` + `build-tar.sh` | `tools/build-release.ps1` | 输出 `.7z`/`.zip` |

## 3. 平台相关的实现选择

### 7-Zip

官方安装包是 NSIS，**7-Zip 的独立版 `7za.exe` 无法解析**（只带 7z/bzip2/gzip/zip codec）。完整支持在 `7z.exe` + `7z.dll` 中。为避免要求管理员安装，`Get-SevenZip` 采用：

1. `cache\7z\7z.exe`；
2. PATH 中的 `7z.exe`；
3. 下载官方 MSI，执行 `msiexec /a <msi> TARGETDIR=... /qn` 做"管理安装"展开，复制 `Files\7-Zip\*` 到 `cache\7z`。

`msiexec /a` 不需要管理员权限。

### 目录联接

上游用符号链接让 `electron/resources` 指向项目 `resources`。Windows 上用 NTFS Junction（不需要开发者模式/管理员）。删除时识别 `ReparsePoint` 并只删链接本身，避免误删真实目录。

### 补丁幂等性

上游用 `cmp -s -n <patch_size>` 判断是否已打补丁。`tools/patch-file.js` 用 Buffer 前缀/后缀比较实现同样语义，重复执行不会叠加补丁。

### Electron 运行时改名（关键）

内置代码用可执行文件名判断运行模式：

```js
function isDev() {
  const _isDev = !!process?.execPath.match('Electron.app')
  const _isWinDev = !!process?.execPath.match('electron.exe')
  return _isDev || _isWinDev
}
```

如果运行时仍叫 `electron.exe`，`isDev()` 为真，`js/<hash>.js` 会把资源根目录上移一级（`path.resolve(__dirname, "../..")`），`js/libs` 于是被解析到 `resources\js\libs`（不存在），主进程在打开窗口前就抛出 `Cannot find module`。表现是只有 `gpu-process`/`utility`/`crashpad`，没有任何窗口，日志停在 `appPath ...`。

腾讯官方包因此把运行时命名为 `_______.exe`。本移植在 `tools\common.ps1` 的 `Confirm-ElectronExecutable` 中把 `electron.exe` 改名为 `wechat-devtools.exe`（幂等），由 `update-electron.ps1` 和 `INSTALL_GYP_SUCCESS` 步骤调用；所有 launcher 都使用新名字。这也与上游 Linux 版行为一致：那边的二进制名是 `electron`，同样不匹配 `Electron.app`。

### CLI 路径归一化

`res/scripts/win/cli.js` 把
`...\AppData\Local\<app>\User Data\<profile>` 映射到
`%WECHAT_DEVTOOLS_DATA_DIR%\app\<profile>`，与 `electron_main.js` 强制的主进程数据路径一致；同时把 `--cli` 的 spawn 目标改成 `cmd /c bin\wechat-devtools.cmd`，否则 Windows 无法直接执行 `.cmd`。

### 原生模块

官方包内是 win32-x64 MSVC 二进制，但 ABI 对应腾讯内置运行时。换用 GitHub 官方 Electron 36.6.0 后：

- 有 VS Build Tools + Python：按上游列表重编译（node ABI 用 `--target=v22.16.0`，Electron 模块用 `--target=36.6.0 --dist-url=https://electronjs.org/headers`）。
- 没有工具链：自动跳过并保留官方二进制；若运行时报 `NODE_MODULE_VERSION` 不匹配，安装构建工具后执行 `tools\rebuild-node-modules.ps1`。

## 4. 尚未覆盖的上游内容

| 上游内容 | 原因 |
|---|---|
| `tools/cross/*`、`docker/*` | Linux/交叉编译专用 |
| `tools/build-{appimage,deb,aur,deepin,tar}.sh` | Linux 包格式；Windows 用 `build-release.ps1` |
| `tools/run-skyline-server.sh`、`patch-skyline.sh` 下载逻辑 | Skyline 官方 Windows 模块可用 |
| `res/aur/*`、`res/*.desktop` | Linux 桌面集成 |
| `docker-compose` | 无对应物 |

这些文件不参与 Windows 运行，未复制进本目录；如需保持仓库完全对称，可从上游原样拷入。

## 5. 验证清单

- [x] `setup-wechat-devtools.ps1 -SkipRebuild` 全流程跑通
- [x] `setup-wechat-devtools.ps1 -SkipRebuild -Clean` 从零重跑成功
- [x] `resources/app.asar` 解包 → 打补丁 → 重新打包
- [x] `bin\wechat-devtools.cmd` 启动 IDE：出现 "Project List" 窗口（运行时已改名 `wechat-devtools.exe`）
- [x] 主进程能加载 `js/libs`、插件与 websocket debugger
- [x] `bin\wechat-devtools-cli.cmd --help` 正常输出 CLI 命令列表
- [x] CLI 把 `.cli` 写入 `<data dir>\app\Default`（不再报 ENOENT）
- [ ] `bin\wechat-devtools-cli.cmd` 与 IDE 端口互通（需先在 IDE 安全设置中开启服务端口）
- [ ] 小程序编译/预览（依赖官方 wcc/wcsc）
