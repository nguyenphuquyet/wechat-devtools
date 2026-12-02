# Nhật ký port: Linux → Windows

Repo gốc: `msojocs/wechat-web-devtools-linux` (nhánh `electron`).
Thư mục này là bản port **1:1 sang Windows native**, giữ nguyên bố cục file,
tên bước và thứ tự patch.

## 1. Upstream thực sự làm gì

Upstream không viết lại WeChat DevTools, mà là pipeline "bộ cài Windows chính
thức + runtime Linux tự dựng":

1. Đọc `conf/config.json` để lấy `wechat_devtools_<version>_win32_x64.exe`
   (bộ cài NSIS).
2. `7z x ... resources` chỉ trích `resources/` (`app.asar` +
   `app.asar.unpacked`).
3. Tải Electron **bản Linux**, xoá `resources/` đi kèm, symlink sang
   `resources` thật.
4. Giải nén `app.asar`, xoá native module chỉ có trên Windows, build lại bằng
   node-gyp, thay ripgrep, `wcc/wcsc`, Skyline, float-pigment.
5. Patch JS cho main process/CLI/đường dẫn dữ liệu, đóng gói lại `app.asar`
   với đúng danh sách unpack.
6. Dùng wrapper bash đặt `APPDATA`/`USERPROFILE`/`XDG_CONFIG_HOME` rồi chạy
   Electron.

Vì vậy bước 3–5 có rất nhiều code chỉ để "giả làm Windows" trên Linux. Trên
Windows, kết quả cuối cùng ấy có thể làm trực tiếp.

## 2. Đối chiếu từng script

| File upstream | File port | Ghi chú |
|---|---|---|
| `tools/setup-wechat-devtools.sh` | `tools/setup-wechat-devtools.ps1` | máy trạng thái + `tmp\.step`, giữ nguyên tên bước |
| `tools/step.sh` | `tools/common.ps1` (`Get/Set/Clear-Step`) | |
| `tools/error-handler.sh` | `tools/common.ps1` (`Invoke-Native` + `$ErrorActionPreference='Stop'`) | lệnh native lỗi là dừng |
| `tools/update-electron.sh` | `tools/update-electron.ps1` | `unzip` → `Expand-Archive`, `ln -sr` → Junction, **đổi tên runtime** |
| `tools/update-wechat-devtools.sh` | `tools/update-wechat-devtools.ps1` | `7z x` trích `resources`, ghi `.build_time` |
| `tools/asar-helper.sh` | `tools/asar-helper.ps1` | danh sách unpack giữ nguyên từng ký tự |
| `tools/rebuild-node-modules.sh` | `tools/rebuild-node-modules.ps1` | có MSVC + Python thì build lại; không thì giữ binary chính thức và cảnh báo |
| `tools/fix-package-name.js` | copy nguyên | |
| `tools/fix-selection-copy-node.js` | viết lại | `~/.config` → `%WECHAT_DEVTOOLS_DATA_DIR%\app\Default` |
| `tools/fix-cli.sh` | `tools/fix-cli.ps1` | file patch đổi thành `res/scripts/win/cli.js` |
| `tools/fix-skill.sh` | `tools/fix-skill.ps1` | prepend/append mỗi thứ một lần |
| `tools/fix-compiler.sh` | `tools/fix-compiler.ps1` | Windows giữ `wcc.exe/wcsc.exe` chính thức |
| `tools/fix-data-path.sh` | `tools/fix-data-path.ps1` | áp `electron_main.js` nguyên bản |
| `tools/fix-other.sh` | `tools/fix-other.ps1` | giữ float-pigment chính thức |
| `tools/patch-skyline.sh` | `tools/patch-skyline.ps1` | giữ Skyline chính thức |
| `tools/fix-core.sh` | `tools/fix-core.ps1` | chỉ chạy khi còn `package.nw` kiểu cũ |
| `tools/wxvpkg_{un,}pack.js` | copy nguyên | |
| `tools/fix-webview-touch-focus.js` | copy nguyên | runtime đã có guard `process.platform !== "linux"` |
| `bin/wechat-devtools` | `bin/wechat-devtools.cmd` | dữ liệu, xoá cache, `.install_path` |
| `bin/wechat-devtools-cli` | `bin/wechat-devtools-cli.cmd` | |
| `bin/wechatide` | `bin/wechatide.cmd` | |
| `bin/node` | `bin/node.cmd` | `ELECTRON_RUN_AS_NODE=1` + cùng đoạn bootstrap JS |
| `res/scripts/*` | copy nguyên | thêm `res/scripts/win/cli.js` cho Windows |
| `tools/build-release.sh` + `build-tar.sh` | `tools/build-release.ps1` | xuất `.7z`/`.zip` |

## 3. Quyết định kỹ thuật theo nền tảng

### 3.1. Đổi tên runtime Electron (quan trọng nhất)

Bộ devtools tự phân biệt "dev" và "production" bằng tên file chạy:

```js
function isDev() {
  const _isDev = !!process?.execPath.match('Electron.app')
  const _isWinDev = !!process?.execPath.match('electron.exe')
  return _isDev || _isWinDev
}
```

Nếu chạy bằng `electron.exe` (tên mặc định của bản tải từ electronjs.org),
`isDev()` trả `true`; khi đó `js/<hash>.js` tính lại gốc tài nguyên:

```js
let s = path.resolve(__dirname, "../");
if (!global.releasePathConfig && (isDev || global.devPathConfig)) {
  s = path.resolve(__dirname, "../..");
}
```

Tức là `libsPath` thành `<thư mục cha của app.asar>\js\libs` — trên Windows là
`resources\js\libs`, không tồn tại, nên `require` ném lỗi ngay trong lúc khởi
tạo DI container. Kết quả: ứng dụng không bao giờ mở cửa sổ (chỉ có
`gpu-process`, `utility`, `crashpad`), log dừng ở dòng `appPath ...`.

Tencent vì thế đặt tên runtime là `_______.exe`. Bản port đổi
`electron.exe` → `wechat-devtools.exe` trong
`Confirm-ElectronExecutable` (`tools/common.ps1`), được gọi từ
`tools/update-electron.ps1` và bước `INSTALL_GYP_SUCCESS`.

Đây là hành vi tương đương với upstream Linux: bên đó binary tên `electron`,
không khớp `Electron.app`, nên luôn ở chế độ production.

### 3.2. 7-Zip

Bộ cài chính thức là NSIS; `7za.exe` rút gọn **không đọc được** (chỉ có codec
7z/bzip2/gzip/zip). Hỗ trợ NSIS nằm ở `7z.exe` + `7z.dll`. Để không phải cài
đặt (và không cần admin), `Get-SevenZip` làm như sau:

1. `cache\7z\7z.exe` nếu đã có;
2. `7z.exe` trong PATH;
3. tải MSI chính thức, chạy `msiexec /a <msi> TARGETDIR=... /qn` (admin
   install, không cần quyền admin), rồi copy `Files\7-Zip\*` vào `cache\7z`.

### 3.3. Junction thay symlink

Upstream dùng symlink để `electron/resources` trỏ về `resources` của dự án.
Windows dùng NTFS Junction (`New-Junction`), không cần Developer Mode hay quyền
admin. Khi xoá, `Remove-DirSafe` nhận diện `ReparsePoint` và chỉ xoá link, không
theo vào thư mục thật.

### 3.4. Patch idempotent

Upstream dùng `cmp -s -n <patch_size>` để biết đã patch chưa. `tools/patch-file.js`
so sánh prefix/suffix bằng Buffer, giữ đúng ngữ nghĩa, chạy lại nhiều lần không
bị chồng patch.

### 3.5. Chuẩn hoá đường dẫn CLI

`res/scripts/win/cli.js` ánh xạ
`...\AppData\Local\<app>\User Data\<profile>` →
`%WECHAT_DEVTOOLS_DATA_DIR%\app\<profile>`, khớp với đường dẫn mà
`electron_main.js` buộc cho main process; đồng thời đổi đích spawn của `--cli`
thành `cmd /c bin\wechat-devtools.cmd` vì Windows không chạy trực tiếp `.cmd`.

### 3.6. Native module

Trong gói chính thức là binary MSVC win32-x64 nhưng build cho ABI runtime của
Tencent. Khi thay bằng Electron 36.6.0 chính thức:

- Có VS Build Tools + Python: build lại theo danh sách của upstream
  (`--target=v22.16.0` cho module node, `--target=36.6.0
  --dist-url=https://electronjs.org/headers` cho module Electron).
- Không có toolchain: tự bỏ qua, giữ binary chính thức; nếu chạy gặp
  `NODE_MODULE_VERSION` thì cài toolchain rồi chạy
  `tools\rebuild-node-modules.ps1`.

### 3.7. Mã hoá console

PowerShell 5.1 đọc file `.ps1` theo code page hệ thống; chuỗi tiếng Trung không
có BOM sẽ làm parser lỗi (`Missing closing '}'`,
`TerminatorExpectedAtEndOfString`). Mọi file `.ps1` trong repo được lưu
**UTF-8 kèm BOM**. Launcher `.cmd` gọi `chcp 65001` để console hiển thị đúng.

## 4. Phần upstream chưa port

| Nội dung upstream | Lý do |
|---|---|
| `tools/cross/*`, `docker/*` | chỉ dành cho Linux/cross-compile |
| `tools/build-{appimage,deb,aur,deepin,tar}.sh` | định dạng gói Linux; Windows dùng `build-release.ps1` |
| `tools/run-skyline-server.sh`, phần tải trong `patch-skyline.sh` | module Skyline Windows chính thức dùng được |
| `res/aur/*`, `res/*.desktop` | tích hợp desktop Linux |
| `docker-compose` | không có tương đương |

Các file này không tham gia chạy trên Windows nên không copy vào đây.

## 5. Danh sách kiểm chứng

- [x] `setup-wechat-devtools.ps1 -SkipRebuild` chạy hết pipeline
- [x] `setup-wechat-devtools.ps1 -SkipRebuild -Clean` chạy lại từ đầu, không lỗi
- [x] `resources/app.asar` giải nén → patch → đóng gói lại
- [x] `bin\wechat-devtools.cmd` mở IDE: cửa sổ "Project List" hiển thị
- [x] Main process nạp đủ `js/libs`, plugin và websocket debugger
- [x] `bin\wechat-devtools-cli.cmd --help` in đúng danh sách lệnh CLI
- [x] CLI ghi `.cli` đúng vào `<data dir>\app\Default` (không còn ENOENT)
- [ ] `bin\wechat-devtools-cli.cmd` nối được cổng IDE (cần bật Service Port)
- [ ] Biên dịch/preview miniprogram (dùng `wcc.exe`/`wcsc.exe` chính thức)
