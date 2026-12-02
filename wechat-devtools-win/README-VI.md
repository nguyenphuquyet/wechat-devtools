# 微信开发者工具 — Bản port Windows native

Đây là bản **port 1:1 sang Windows native** của
[msojocs/wechat-web-devtools-linux](https://github.com/msojocs/wechat-web-devtools-linux).

Dự án gốc dùng toolchain bash/ELF để biến bộ cài Windows chính thức của Tencent
thành một ứng dụng Electron chạy trên Linux. Bản port này giữ nguyên cấu trúc
thư mục, tên từng bước trong pipeline và thứ tự patch, nhưng thay bash bằng
PowerShell và dùng các công cụ đa nền tảng (Node.js, 7-Zip, curl).

> Tài liệu tiếng Trung: [README-WINDOWS.md](README-WINDOWS.md) ·
> Nhật ký port chi tiết: [docs/PORTING-VI.md](docs/PORTING-VI.md)

## 1. Đối chiếu với upstream

| Upstream (Linux) | Bản port (Windows) |
|---|---|
| `tools/*.sh` | `tools/*.ps1` (logic tương ứng 1-1) |
| `bin/wechat-devtools` | `bin/wechat-devtools.cmd` |
| `bin/wechat-devtools-cli` | `bin/wechat-devtools-cli.cmd` |
| `bin/node` | `bin/node.cmd` (`ELECTRON_RUN_AS_NODE`) |
| `wget -c` | `curl.exe -L -C -` (có resume) |
| `unzip` / `7z` | `Expand-Archive` / `7z.exe` đầy đủ (giải nén MSI, không cần admin) |
| `ln -sr` | `New-Item -ItemType Junction` |
| `sed -i` / `cmp -n` | `tools/patch-file.js` (idempotent, so sánh từng byte) |
| Thư mục dữ liệu `~/.config` | `%LOCALAPPDATA%\wechat-devtools` |

## 2. Yêu cầu hệ thống

- Windows 10 1803+ / Windows 11 (cần `curl.exe`; nếu thiếu sẽ tự dùng
  `Invoke-WebRequest`)
- Node.js 22 LTS (kèm npm/npx) để build
- Tuỳ chọn: Visual Studio Build Tools 2022 (MSVC x64) + Python 3 để biên dịch
  lại native module

## 3. Cài đặt và chạy

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\setup-wechat-devtools.ps1
```

Các tham số thường dùng:

```powershell
# Bỏ qua biên dịch lại native module (tự bỏ qua nếu máy không có MSVC)
powershell ... -File tools\setup-wechat-devtools.ps1 -SkipRebuild

# Xoá electron/ và resources/ rồi cài lại từ đầu
powershell ... -File tools\setup-wechat-devtools.ps1 -Clean

# Ghim phiên bản developer tools
powershell ... -File tools\setup-wechat-devtools.ps1 -Version 2.02.2609250
```

Sau khi cài xong:

```bat
bin\wechat-devtools.cmd                 :: mở IDE
bin\wechat-devtools-cli.cmd --help      :: CLI V2
bin\wechatide.cmd                       :: skill runner
```

Đóng gói bản phát hành:

```powershell
powershell ... -File tools\build-release.ps1 -Version v2.02.2609250 -Format 7z
```

### Build tự động trên GitHub Actions

Workflow [`.github/workflows/build-windows.yml`](../.github/workflows/build-windows.yml) chạy trên
`windows-latest` và tạo file `WeChat_Dev_Tools_<version>_x64_windows.zip`:

- tự chạy khi push lên `main` (bỏ qua commit chỉ sửa `.md`) và khi push tag `v*`;
- chạy tay từ tab **Actions** → **Build Windows** → **Run workflow**
  (bật `rebuild_native` nếu muốn biên dịch lại native module);
- artifact được lưu 14 ngày; tag `v*` còn được đính kèm vào GitHub Release.

Mặc định CI dùng `-SkipRebuild`: bản cài chính thức đã kèm binary win32-x64 nên không cần
MSVC/Python, nhờ vậy build nhanh và ổn định.

## 4. Các bước pipeline

`tools/setup-wechat-devtools.ps1` dùng `tmp\.step` để ghi nhớ tiến độ, giống
upstream, nên có thể chạy tiếp khi bị ngắt:

1. `INSTALL_START` — dọn `electron/`, `resources/`
2. `INSTALL_NPM_CONFIG_SUCCESS` — chuẩn bị `asar`, `node-gyp`, 7-Zip bản đầy đủ
3. `INSTALL_GYP_SUCCESS` — tải và giải nén Electron (win32-x64), **đổi tên
   runtime** (xem mục 6)
4. `INSTALL_ELECTRON_SUCCESS` — dùng 7-Zip trích `resources` từ bộ cài NSIS
   chính thức
5. `INSTALL_WECHAT_SUCCESS` — tắt tự động copy khi bôi đen trong editor
6. `INSTALL_FIX_SUCCESS` — biên dịch lại native module (có thể bỏ qua)
7. `INSTALL_REBUILD_SUCCESS` — áp toàn bộ patch runtime và đóng gói lại
   `app.asar`

## 5. Thư mục dữ liệu

Mặc định: `%LOCALAPPDATA%\wechat-devtools\app`, đổi được bằng biến môi trường
`WECHAT_DEVTOOLS_DATA_DIR`.

`fix-data-path` chuyển toàn bộ đường dẫn dữ liệu của IDE về đây;
`bin/wechat-devtools-cli.cmd` và `res/scripts/win/cli.js` dùng cùng quy tắc nên
CLI và IDE nhận ra nhau.

## 6. Vì sao runtime phải đổi tên?

Đây là điểm quan trọng nhất khi port sang Windows.

Trong `js/<hash>.js` của bộ devtools có hàm:

```js
function isDev() {
  const _isDev = !!process?.execPath.match('Electron.app')
  const _isWinDev = !!process?.execPath.match('electron.exe')
  return _isDev || _isWinDev
}
```

Nếu file chạy vẫn tên `electron.exe`, ứng dụng coi mình đang ở **chế độ dev** và
tính lại gốc tài nguyên:

```js
let s = path.resolve(__dirname, "../");
if (!global.releasePathConfig && (isDev || global.devPathConfig)) {
  s = path.resolve(__dirname, "../..");   // <-- trỏ ra ngoài app.asar
}
```

Khi đó `js/libs`, `html/`, `static/` bị tìm ở thư mục cha của `app.asar`
(ví dụ `resources\js\libs`) — không tồn tại — nên main process ném
`Cannot find module ...` trước khi kịp mở cửa sổ. Kết quả: chỉ có tiến trình
`gpu-process`/`utility`/`crashpad`, không có cửa sổ nào.

Bộ cài chính thức của Tencent vì thế đặt tên runtime là `_______.exe`. Bản port
này làm tương tự: sau khi giải nén Electron, `tools/update-electron.ps1` đổi
`electron.exe` → `wechat-devtools.exe` (hàm `Confirm-ElectronExecutable` trong
`tools/common.ps1`). Mọi launcher đều dùng tên mới.

## 7. Khác biệt nền tảng (có chủ đích)

| Bước | Upstream | Windows |
|---|---|---|
| `fix-compiler` | thay `wcc.exe`/`wcsc.exe` bằng bản ELF | dùng `wcc.exe`/`wcsc.exe` chính thức |
| `patch-skyline` | tải module Skyline bản Linux | giữ module win32-x64 chính thức |
| `fix-other` | tải float-pigment bản Linux | giữ module win32-x64 chính thức |
| `rebuild-node-modules` | xoá module chỉ có trên Windows, thay ripgrep, cross-compile | giữ module, biên dịch lại bằng MSVC theo header Electron (không có toolchain thì tự bỏ qua) |
| `fix-core` | sửa `package.nw/core.wxvpkg` | bản mới dùng `app.asar`, tự bỏ qua |
| `res/scripts/cli.js` | đường dẫn `.config` + launcher bash | `res/scripts/win/cli.js` + launcher `.cmd` |

`res/scripts/electron_main.js` (chuyển hướng thư mục dữ liệu),
`fix-package-name`, `fix-cli`, `fix-skill`, `fix-data-path` là logic độc lập nền
tảng nên được giữ nguyên.

## 8. Xử lý sự cố

**Không có cửa sổ, chỉ có tiến trình nền**
Kiểm tra runtime có đúng tên `electron\wechat-devtools.exe` không (mục 6). Nếu
đang có `electron.exe`, chạy lại `tools\update-electron.ps1` hoặc
`tools\setup-wechat-devtools.ps1`.

**`[devtools] 已有运行中的实例` (đã có instance đang chạy)**
Electron dùng single-instance lock. Hãy đóng hết tiến trình
`wechat-devtools.exe` (kể cả tiến trình con) rồi mở lại; đôi khi cần đợi vài
giây sau khi kill.

**`IDE service port disabled` / `工具的服务端口已关闭` khi chạy CLI**
Đây là mặc định an toàn của IDE, không phải lỗi port. Mở IDE → 设置 / Settings
→ 安全设置 / Security Settings → bật **服务端口 / Service Port**. Sau đó CLI và
IDE dùng chung `<data dir>\app\Default\.cli`, `.ide`, `.ide-status` nên
`bin\wechat-devtools-cli.cmd` nhận ra IDE đang chạy. Có thể chạy CLI trong một
terminal tương tác rồi trả lời `y` để bật ngay.

**`NODE_MODULE_VERSION` mismatch**
Native module trong gói chính thức được build cho runtime của Tencent. Cài
Visual Studio Build Tools + Python 3 rồi chạy:

```powershell
powershell ... -File tools\rebuild-node-modules.ps1
```

**Lỗi đọc file `.ps1` (Missing closing '}' / TerminatorExpectedAtEndOfString)**
Mọi file `.ps1` phải lưu bằng **UTF-8 có BOM**, nếu không PowerShell 5.1 sẽ
đọc sai các chuỗi tiếng Trung. Script trong repo đã được lưu đúng; khi sửa tay
hãy giữ nguyên BOM.

**7-Zip không mở được bộ cài NSIS**
Bản `7za.exe` rút gọn không hỗ trợ NSIS. Script dùng `msiexec /a` để trải MSI
(không cần quyền admin) lấy `7z.exe` + `7z.dll` đầy đủ vào `cache\7z`.

## 9. Bản quyền

Toàn bộ nội dung devtools thuộc về Tencent. Dự án này chỉ phục vụ học tập và
nghiên cứu, xem [license.md](license.md).
