# 微信开发者工具 Windows 原生移植版

本目录是 [msojocs/wechat-web-devtools-linux](https://github.com/msojocs/wechat-web-devtools-linux) 的 **1:1 Windows 原生移植**。原项目用 bash/ELF 工具链把腾讯官方 Windows 安装包改造成 Linux 可运行的 Electron 应用；本移植保留同样的流水线结构，改用 PowerShell + 跨平台 Node 脚本，产出 Windows 原生可运行的版本。

> Hướng dẫn tiếng Việt: [README-VI.md](README-VI.md) · Nhật ký port: [docs/PORTING-VI.md](docs/PORTING-VI.md)

## 与上游的对应关系

| 上游 (Linux) | 本移植 (Windows) |
|---|---|
| `tools/*.sh` | `tools/*.ps1`（逻辑一一对应） |
| `bin/wechat-devtools` | `bin/wechat-devtools.cmd` |
| `bin/wechat-devtools-cli` | `bin/wechat-devtools-cli.cmd` |
| `bin/node` | `bin/node.cmd`（`ELECTRON_RUN_AS_NODE`） |
| `wget -c` | `curl.exe -L -C -`（带断点续传） |
| `unzip` / `7z` | `Expand-Archive` / 完整版 `7z.exe`（MSI 管理安装展开，无需管理员） |
| `ln -sr` | `New-Item -ItemType Junction` |
| `sed -i` / `cmp -n` 补丁 | `tools/patch-file.js`（幂等，逐字节比较） |
| 数据目录 `~/.config` | `%LOCALAPPDATA%\wechat-devtools` |

## 平台差异（有意为之，不是缺失）

上游有相当一部分代码只是为了"在 Linux 上模拟 Windows"，这些在 Windows 上必须保持原生行为：

| 步骤 | 上游行为 | Windows 行为 |
|---|---|---|
| `fix-compiler` | 用 `wx-compiler` 的 ELF 替换 `wcc.exe`/`wcsc.exe` | 直接使用官方 `wcc.exe`/`wcsc.exe` |
| `patch-skyline` | 下载 Linux 版 Skyline 模块 | 保留官方 win32-x64 模块 |
| `fix-other` | 下载 Linux 版 float-pigment | 保留官方 win32-x64 模块 |
| `rebuild-node-modules` | 删除 Windows-only 模块、替换 ripgrep、交叉编译 | 保留模块，用 MSVC 针对 Electron 头文件重编译（无工具链时自动跳过） |
| `fix-core` | 修改 `package.nw/core.wxvpkg` | 新版已改用 `app.asar`，自动跳过 |
| `res/scripts/cli.js` | 使用 `.config` 路径与 bash launcher | `res/scripts/win/cli.js`，`.cmd` launcher |

`res/scripts/electron_main.js`（数据目录重定向）、`fix-package-name`、`fix-cli`、`fix-skill`、`fix-data-path` 为平台无关逻辑，原样保留。

## 系统要求

- Windows 10 1803+ / Windows 11（需要 `curl.exe`；缺失时自动回退到 `Invoke-WebRequest`）
- Node.js 22 LTS（含 npm/npx），用于构建
- 可选：Visual Studio Build Tools 2022（MSVC x64）+ Python 3，用于重编译原生模块

## 使用

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\setup-wechat-devtools.ps1
```

常用参数：

```powershell
# 跳过原生模块重编译（没有 VS Build Tools 时自动跳过）
powershell ... -File tools\setup-wechat-devtools.ps1 -SkipRebuild

# 清空 electron/ 与 resources/ 后重装
powershell ... -File tools\setup-wechat-devtools.ps1 -Clean

# 指定开发者工具版本
powershell ... -File tools\setup-wechat-devtools.ps1 -Version 2.02.2609250
```

构建完成后：

```bat
bin\wechat-devtools.cmd                 :: 启动 IDE
bin\wechat-devtools-cli.cmd --help      :: 命令行 V2
bin\wechatide.cmd                       :: skill runner
```

打包发布：

```powershell
powershell ... -File tools\build-release.ps1 -Version v2.02.2609250 -Format 7z
```

## 流水线步骤

`tools/setup-wechat-devtools.ps1` 与上游一样用 `tmp\.step` 记录进度，可断点续跑：

1. `INSTALL_START` — 清理 `electron/`、`resources/`
2. `INSTALL_NPM_CONFIG_SUCCESS` — 准备 `asar`、`node-gyp`、完整版 7-Zip
3. `INSTALL_GYP_SUCCESS` — 下载并展开 Electron（win32-x64）
4. `INSTALL_ELECTRON_SUCCESS` — 用 7-Zip 从官方 NSIS 安装包中抽取 `resources`
5. `INSTALL_WECHAT_SUCCESS` — 关闭编辑器选中自动复制
6. `INSTALL_FIX_SUCCESS` — 重编译原生模块（可跳过）
7. `INSTALL_REBUILD_SUCCESS` — 应用全部运行时补丁并重新打包 `app.asar`

## 数据目录

默认 `%LOCALAPPDATA%\wechat-devtools\app`，可用 `WECHAT_DEVTOOLS_DATA_DIR` 覆盖。`fix-data-path` 会把 IDE 的数据路径统一到这里，`bin/wechat-devtools-cli.cmd` 与 `res/scripts/win/cli.js` 使用同一规则，因此 CLI 与 IDE 能互相发现。

## 已知限制

- 原生模块重编译需要 MSVC + Python；缺失时保留官方二进制，若 Electron ABI 与官方运行时不一致会报 `NODE_MODULE_VERSION` 错误。
- 官方安装包结构随版本变化；`asar` 解包/打包的 unpack 列表若失效，需同步更新 `tools/asar-helper.ps1`。
- 版权归腾讯所有，本项目仅用于学习交流，见 `license.md`。
