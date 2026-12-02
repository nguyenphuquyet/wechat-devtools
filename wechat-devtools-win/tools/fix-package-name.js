#!/usr/bin/env node
const path = require("path");
const fs = require("fs");

const parseFile = function (path) {

    if (!fs.existsSync(path)) {
        // The unpacked tree is authoritative for package.json; when only
        // app.asar is present there is nothing to patch here.
        console.log(`${path} does not exist, skipped`)
        return;
    }
    let content = JSON.parse(fs.readFileSync(path, "utf8"));

    content.name = content.productName = "wechat-devtools";
    // 开启调试，更新参数
    // content['chromium-args'] = content['chromium-args']
    //                             .replace('--disable-devtools', '--mixed-context')
    //                             .replace('--ignore-gpu-blacklist', '--ignore-gpu-blocklist')
    //                             // fix worker, issue #145
    //                             .replace('--js-flags=--harmony-weak-refs', '--enable-features=SharedArrayBuffer')
    // content.window.height = content.window.width = 1000
    fs.writeFileSync(path, JSON.stringify(content));

};

let basedir = __dirname;
if(undefined !== process.env['srcdir'])
    basedir = process.env['srcdir'] + '/tools';
for (const packageDir of ["app", "app.asar.unpacked"]) {
    parseFile(path.resolve(basedir, `../resources/${packageDir}/package.json`));
    // parseFile(path.resolve(basedir, `../resources/${packageDir}/package-lock.json`));
}
