#!/usr/bin/env node
// Windows port of tools/fix-selection-copy-node.js
// The upstream script hard-codes ~/.config/wechat_devtools; on Windows the
// patched data directory lives under WECHAT_DEVTOOLS_DATA_DIR.
"use strict";

const path = require("path");
const os = require("os");
const fs = require("fs");

console.info("Patching editor selection copy configs");

const dataDir = process.env.WECHAT_DEVTOOLS_DATA_DIR
    || path.join(process.env.LOCALAPPDATA || os.homedir(), "wechat-devtools");

const configPath = path.join(dataDir, "app", "Default", "Editor", "User", "settings.json");
let config = {};
if (fs.existsSync(configPath)) {
    try {
        config = JSON.parse(fs.readFileSync(configPath, "utf8"));
    } catch (error) {
        console.warn(`cannot parse ${configPath}: ${error.message}`);
        config = {};
    }
}

config["editor.selectionClipboard"] = false;

fs.mkdirSync(path.dirname(configPath), { recursive: true });
fs.writeFileSync(configPath, JSON.stringify(config, null, 4));
console.info(`wrote ${configPath}`);
