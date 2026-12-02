#!/usr/bin/env node
// tools/build-vi-locale.js
//
// Generates res/locale/vi.js (Vietnamese dictionary for the renderer locale
// service) from the official English dictionary inside the installed app.
//
// The dictionary is a flat { KEY: 'text with %s placeholders' } object. We
// translate the values, keep the keys, and protect placeholders/markup so a
// broken translation can never reach the UI. Results are cached in
// tmp/vi-translate-cache.json, so re-running only translates new strings.
//
// Usage:
//   node tools/build-vi-locale.js --en <path to the en dictionary js>
//        [--out res/locale/vi.js] [--no-cache]

const fs = require('fs');
const path = require('path');
const https = require('https');

const ROOT = path.resolve(__dirname, '..');
const CACHE_FILE = path.join(ROOT, 'tmp', 'vi-translate-cache.json');

function parseArgs(argv) {
    const out = {};
    for (let i = 0; i < argv.length; i++) {
        const arg = argv[i];
        if (arg === '--no-cache') out.noCache = true;
        else if (arg.startsWith('--')) out[arg.slice(2)] = argv[++i];
    }
    return out;
}

const args = parseArgs(process.argv.slice(2));
if (!args.en) {
    console.error('usage: node tools/build-vi-locale.js --en <en-dictionary.js> [--out res/locale/vi.js]');
    process.exit(1);
}

const enPath = path.resolve(ROOT, args.en);
const outPath = path.resolve(ROOT, args.out || 'res/locale/vi.js');

// Values that machine translation gets wrong in a developer-tools context.
// Exact matches only, so sentences are never mangled.
const EXACT = {
    'OK': 'OK',
    'Cancel': 'Hủy',
    'Confirm': 'Xác nhận',
    'Close': 'Đóng',
    'Open': 'Mở',
    'Save': 'Lưu',
    'Delete': 'Xóa',
    'Remove': 'Xóa',
    'Add': 'Thêm',
    'Create': 'Tạo',
    'Edit': 'Sửa',
    'Copy': 'Sao chép',
    'Paste': 'Dán',
    'Cut': 'Cắt',
    'Undo': 'Hoàn tác',
    'Redo': 'Làm lại',
    'Search': 'Tìm kiếm',
    'Replace': 'Thay thế',
    'Refresh': 'Làm mới',
    'Reload': 'Tải lại',
    'Retry': 'Thử lại',
    'Settings': 'Cài đặt',
    'Project': 'Dự án',
    'Projects': 'Dự án',
    'Open Project': 'Mở dự án',
    'Project List': 'Danh sách dự án',
    'New Project': 'Dự án mới',
    'Import Project': 'Nhập dự án',
    'Compile': 'Biên dịch',
    'Compiled': 'Đã biên dịch',
    'Build': 'Build',
    'Preview': 'Xem trước',
    'Upload': 'Tải lên',
    'Download': 'Tải xuống',
    'Downloading': 'Đang tải xuống',
    'Loading': 'Đang tải',
    'Clear Cache': 'Xóa bộ nhớ đệm',
    'Clear file cache': 'Xóa bộ nhớ đệm tệp',
    'Service Port': 'Cổng dịch vụ',
    'Network': 'Mạng',
    'Storage': 'Bộ nhớ',
    'Performance': 'Hiệu năng',
    'Debugger': 'Trình gỡ lỗi',
    'Debug': 'Gỡ lỗi',
    'Simulator': 'Trình giả lập',
    'Compiler': 'Trình biên dịch',
    'Workspace': 'Không gian làm việc',
    'File': 'Tệp',
    'Folder': 'Thư mục',
    'Terminal': 'Terminal',
    'Console': 'Console',
    'Source': 'Mã nguồn',
    'Sources': 'Mã nguồn',
    'Version': 'Phiên bản',
    'Update': 'Cập nhật',
    'Install': 'Cài đặt',
    'Restart': 'Khởi động lại',
    'Login': 'Đăng nhập',
    'Logout': 'Đăng xuất',
    'Account': 'Tài khoản',
    'Error': 'Lỗi',
    'Warning': 'Cảnh báo',
    'Success': 'Thành công',
    'Failed': 'Thất bại',
    'Failure': 'Thất bại',
    'Yes': 'Có',
    'No': 'Không',
    'Enabled': 'Đã bật',
    'Disabled': 'Đã tắt',
    'On': 'Bật',
    'Off': 'Tắt',
    'Language': 'Ngôn ngữ',
    'General': 'Chung',
    'Appearance': 'Giao diện',
    'Shortcuts': 'Phím tắt',
    'Security': 'Bảo mật',
    'Security Settings': 'Cài đặt bảo mật',
    'Notifications': 'Thông báo',
    'Mini Program': 'Mini Program',
    'Cloud Development': 'Phát triển đám mây',
    'Upload Code': 'Tải mã lên',
    'Preview Code': 'Xem trước mã',
    'Compile Mode': 'Chế độ biên dịch',
    'Normal Compilation': 'Biên dịch thường',
    'Ordinary Compilation': 'Biên dịch thường',
    'Compilation Configuration': 'Cấu hình biên dịch',
    'Add Compilation Conditions': 'Thêm điều kiện biên dịch',
    'Foreground and Background Switch': 'Chuyển tiền cảnh / hậu cảnh',
    'Jump to File': 'Chuyển đến tệp',
    'Jump to Recent File': 'Chuyển đến tệp gần đây',
    'Show All Commands': 'Hiện tất cả lệnh',
    'Previous Editor': 'Trình soạn thảo trước',
    'Next Editor': 'Trình soạn thảo tiếp theo',
    'Open Eval Window': 'Mở cửa sổ đánh giá',
    'Help': 'Trợ giúp',
    'About': 'Giới thiệu',
    'Backward': 'Lùi',
    'Forward': 'Tiến',
    'Select Address Bar': 'Thanh địa chỉ',
    'Interface': 'Cửa sổ',
    'Exit': 'Thoát',
    'Clip': 'Cắt',
    'Outdent': 'Giảm thụt lề',
    'Indent': 'Thụt lề',
    'Formatting code': 'Định dạng mã',
    'Code Up One Line': 'Di chuyển dòng lên',
    'Code Down One Line': 'Di chuyển dòng xuống',
    'Global Search': 'Tìm kiếm toàn bộ',
    'Layout': 'Bố cục',
    'Debug Editor': 'Gỡ lỗi trình soạn thảo',
    'Debug Debugger': 'Gỡ lỗi trình gỡ lỗi',
    'Debug Git Manager': 'Gỡ lỗi trình quản lý Git',
    'Debug Plugin Background': 'Gỡ lỗi plugin nền',
    'Debug Cloud Console': 'Gỡ lỗi Cloud Console',
    'Debug Weixin Devtools': 'Gỡ lỗi Weixin Devtools',
    'Debug Weixin Devtools Main Process': 'Gỡ lỗi tiến trình chính Weixin Devtools',
    'Debug Weixin Devtools Main Process with Chrome': 'Gỡ lỗi tiến trình chính Weixin Devtools bằng Chrome',
    'Debug Weixin Devtools Compile Process': 'Gỡ lỗi tiến trình biên dịch Weixin Devtools',
    'Debug Wechat Functionality': 'Gỡ lỗi chức năng WeChat',
    'Run Native': 'Chạy native',
    'Native Environment Check': 'Kiểm tra môi trường native',
    'Android MiniApp Assistant': 'Trợ lý MiniApp Android',
    'IOS MiniApp Assistant': 'Trợ lý MiniApp iOS',
    'Clear simulator cache': 'Xóa bộ nhớ đệm trình giả lập',
    'Clear sign cache': 'Xóa bộ nhớ đệm chữ ký',
    'Clear iOS appleId sign cache': 'Xóa bộ nhớ đệm chữ ký Apple ID (iOS)',
    'Clear iOS certificate sign cache': 'Xóa bộ nhớ đệm chữ ký chứng chỉ (iOS)',
    'Clear authorization data': 'Xóa dữ liệu ủy quyền',
    'Clear Subscription authorization data': 'Xóa dữ liệu ủy quyền đăng ký',
    'Clear data cache': 'Xóa bộ nhớ đệm dữ liệu',
    'Clear login status': 'Xóa trạng thái đăng nhập',
    'Clear network cache': 'Xóa bộ nhớ đệm mạng',
    'Add New Tap': 'Thêm tab mới',
    'Add New Tab': 'Thêm tab mới',
    'Revert Default Layout': 'Khôi phục bố cục mặc định',
    'Preview In Simulator': 'Xem trước trong trình giả lập',
    'Simulator Multi-account Debugging': 'Gỡ lỗi đa tài khoản trên trình giả lập',
    'Multi-account Debugging': 'Gỡ lỗi đa tài khoản',
    'Cloud Test': 'Kiểm thử trên đám mây',
    'Create Mini Code': 'Tạo Mini Code',
    'Create Mini Code (Base On Current Project)': 'Tạo Mini Code (dựa trên dự án hiện tại)',
    'Import Mini Code': 'Nhập Mini Code',
    'Quick Experience Development Version': 'Bản phát triển dùng thử nhanh',
    'Use Newest Stable Version': 'Dùng phiên bản ổn định mới nhất',
    'Export Skill': 'Xuất Skill',
    'Copy Skill Install Prompt': 'Sao chép hướng dẫn cài Skill',
    'Current Version': 'Phiên bản hiện tại',
    'Developer Community': 'Cộng đồng nhà phát triển',
    'Developer Documentation': 'Tài liệu nhà phát triển',
    'Service Market': 'Chợ dịch vụ',
    'Devtools Tutorial': 'Hướng dẫn Devtools',
    'Devtools Q&A': 'Hỏi đáp Devtools',
    'Upload Logs': 'Tải nhật ký lên',
    'Weixin Work Community': 'Cộng đồng Weixin Work',
    'Change Development Mode': 'Đổi chế độ phát triển',
    'Weixin Web Pages': 'Trang web Weixin',
    'View All Projects': 'Xem tất cả dự án',
    'Create miniapp plugin(based on current miniapp)': 'Tạo plugin miniapp (dựa trên miniapp hiện tại)',
    'Close Current Project': 'Đóng dự án hiện tại',
    'Hot Key Settings': 'Cài đặt phím tắt',
    'Proxy Settings': 'Cài đặt proxy',
    'Description': 'Mô tả',
    'Custom': 'Tùy chỉnh',
    'Compiling': 'Đang biên dịch %s',
    'Other files compilation completed': 'Đã biên dịch xong các tệp khác',
    'Import': 'Nhập',
    'Mini Code': 'Mini Code',
    'Mini App': 'MiniApp',
    'Mini Game': 'Mini Game',
    'Other': 'Khác',
    'Official Account Web': 'Web Official Account',
    'Official account simulator': 'Trình giả lập Official Account',
    'Official account debugger': 'Trình gỡ lỗi Official Account',
    'Official Account CloudBase': 'CloudBase Official Account',
    '请输入证书有效期': 'Vui lòng nhập thời hạn hiệu lực của chứng chỉ',
    '建议填写，请输入你的组织单元，例如部门名称': 'Khuyến nghị điền: nhập đơn vị tổ chức của bạn, ví dụ tên phòng ban',
};

// Safe phrase-level fixes for terms that Google translates inconsistently.
// Longest first, applied after translation.
const PHRASES = [
    ['Chương trình nhỏ', 'Mini Program'],
    ['chương trình nhỏ', 'Mini Program'],
    ['ứng dụng nhỏ', 'MiniApp'],
    ['Trò chơi nhỏ', 'Mini Game'],
    ['trò chơi nhỏ', 'Mini Game'],
    ['Mã nhỏ', 'Mini Code'],
    ['mã nhỏ', 'Mini Code'],
    ['Trình mô phỏng', 'Trình giả lập'],
    ['trình mô phỏng', 'trình giả lập'],
    ['Trang web tài khoản chính thức', 'Web Official Account'],
    ['Kỹ năng', 'Skill'],
    ['kỹ năng', 'skill'],
    ['plug-in', 'plugin'],
    ['Plug-in', 'Plugin'],
    ['applet', 'Mini Program'],
    ['biên soạn', 'biên dịch'],
    ['trình mô phỏng', 'trình giả lập'],
    ['Phong tục', 'Tùy chỉnh'],
    ['Sự miêu tả', 'Mô tả'],
    ['Giúp đỡ', 'Trợ giúp'],
    ['Phía trước', 'Tiến'],
    ['Lùi lại', 'Lùi'],
    ['Cảng dịch vụ', 'Cổng dịch vụ'],
];

function applyPhrases(text) {
    let out = text;
    for (const [from, to] of PHRASES) out = out.split(from).join(to);
    return out;
}

// Placeholders, markup and URLs must survive translation byte for byte.
const PROTECT_PATTERNS = [
    /%(\d+\$)?[sdif]/g,
    /\{[^{}]*\}/g,
    /<\/?[a-zA-Z][^>]*>/g,
    /https?:\/\/[^\s"'<>]+/g,
    /\\n/g,
];

function protect(text) {
    const tokens = [];
    let out = text;
    for (const re of PROTECT_PATTERNS) {
        out = out.replace(re, (m) => {
            const token = `\u27e6\u27e6${tokens.length}\u27e7\u27e7`;
            tokens.push(m);
            return token;
        });
    }
    return { text: out, tokens };
}

function restore(text, tokens) {
    return text.replace(/\u27e6\u27e6(\d+)\u27e7\u27e7/g, (_, i) => tokens[Number(i)]);
}

function sameProtected(a, b) {
    const count = (s) => {
        let n = 0;
        for (const re of PROTECT_PATTERNS) n += (s.match(re) || []).length;
        return n;
    };
    return count(a) === count(b);
}

function translateBatch(texts) {
    return new Promise((resolve, reject) => {
        const body = texts.map((t) => 'q=' + encodeURIComponent(t)).join('&');
        const req = https.request({
            hostname: 'translate.googleapis.com',
            path: '/translate_a/t?client=gtx&sl=en&tl=vi',
            method: 'POST',
            headers: {
                'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8',
                'Content-Length': Buffer.byteLength(body),
                'User-Agent': 'Mozilla/5.0',
            },
        }, (res) => {
            let data = '';
            res.setEncoding('utf8');
            res.on('data', (chunk) => { data += chunk; });
            res.on('end', () => {
                if (res.statusCode !== 200) {
                    reject(new Error(`HTTP ${res.statusCode}: ${data.slice(0, 120)}`));
                    return;
                }
                try {
                    const parsed = JSON.parse(data);
                    resolve(Array.isArray(parsed) ? parsed : [parsed]);
                } catch (e) {
                    reject(new Error(`bad response: ${data.slice(0, 120)}`));
                }
            });
        });
        req.on('error', reject);
        req.end(body);
    });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function translateOne(text, cache) {
    if (Object.prototype.hasOwnProperty.call(EXACT, text)) return EXACT[text];
    if (!/[A-Za-z]/.test(text)) return text;

    const { text: protectedText, tokens } = protect(text);
    const lines = protectedText.split('\n');
    const result = [];

    for (const line of lines) {
        if (!line.trim() || !/[A-Za-z]/.test(line)) {
            result.push(line);
            continue;
        }
        if (Object.prototype.hasOwnProperty.call(cache, line)) {
            result.push(cache[line]);
            continue;
        }
        let translated = '';
        let lastError = null;
        for (let attempt = 0; attempt < 4; attempt++) {
            try {
                const [value] = await translateBatch([line]);
                if (typeof value === 'string' && value.trim()) {
                    translated = value;
                    break;
                }
            } catch (e) {
                lastError = e;
                await sleep(400 * (attempt + 1));
            }
        }
        if (!translated) {
            if (lastError) console.warn('translate failed, keeping English:', JSON.stringify(line.slice(0, 60)), '-', lastError.message);
            translated = line;
        }
        cache[line] = translated;
        result.push(translated);
        await sleep(30);
    }

    let joined = result.join('\n');
    joined = restore(joined, tokens);
    if (!sameProtected(text, joined)) return text; // never break the UI
    return joined;
}

(async () => {
    const en = require(enPath).config;
    const keys = Object.keys(en);

    let cache = {};
    if (!args.noCache && fs.existsSync(CACHE_FILE)) {
        try { cache = JSON.parse(fs.readFileSync(CACHE_FILE, 'utf8')); } catch (e) { cache = {}; }
    }

    // Pre-pass: translate unique protected lines in batches so the endpoint is
    // used efficiently, then per-value assembly is instant.
    const uniqueLines = new Set();
    for (const value of Object.values(en)) {
        if (Object.prototype.hasOwnProperty.call(EXACT, value)) continue;
        const { text } = protect(String(value));
        for (const line of text.split('\n')) {
            if (line.trim() && /[A-Za-z]/.test(line) && !Object.prototype.hasOwnProperty.call(cache, line)) {
                uniqueLines.add(line);
            }
        }
    }

    const pending = [...uniqueLines];
    console.log(`unique lines to translate: ${pending.length}`);
    const BATCH = 25;
    for (let i = 0; i < pending.length; i += BATCH) {
        const batch = pending.slice(i, i + BATCH);
        let values = null;
        for (let attempt = 0; attempt < 5; attempt++) {
            try { values = await translateBatch(batch); break; } catch (e) {
                await sleep(600 * (attempt + 1));
            }
        }
        if (!values) { values = batch; }
        if (values.length !== batch.length) values = batch;
        batch.forEach((line, idx) => {
            const value = values[idx];
            cache[line] = typeof value === 'string' && value.trim() ? value : line;
        });
        const done = Math.min(i + BATCH, pending.length);
        if (done % 250 === 0 || done === pending.length) console.log(`  ${done}/${pending.length}`);
        fs.writeFileSync(CACHE_FILE, JSON.stringify(cache, null, 0));
        await sleep(80);
    }

    const config = {};
    for (const key of keys) {
        const source = String(en[key]);
        if (Object.prototype.hasOwnProperty.call(EXACT, source)) {
            config[key] = EXACT[source];
            continue;
        }
        const { text, tokens } = protect(source);
        const translated = text.split('\n').map((line) => {
            if (!line.trim() || !/[A-Za-z]/.test(line)) return line;
            return cache[line] || line;
        }).join('\n');
        const value = applyPhrases(restore(translated, tokens));
        config[key] = sameProtected(source, value) ? value : source;
    }

    const header = [
        '// res/locale/vi.js',
        '// Vietnamese dictionary generated by tools/build-vi-locale.js.',
        '// Keys mirror the official English dictionary; missing keys fall back to',
        '// English at runtime (the locale service merges this file over en).',
        '// Machine translation + exact-match glossary: review strings as needed.',
        '',
        'exports.config = ' + JSON.stringify(config, null, 4) + ';',
        '',
    ].join('\n');

    fs.mkdirSync(path.dirname(outPath), { recursive: true });
    fs.writeFileSync(outPath, header, 'utf8');
    console.log(`wrote ${outPath}: ${Object.keys(config).length} keys`);
})().catch((e) => {
    console.error(e.stack || e.message);
    process.exit(1);
});
