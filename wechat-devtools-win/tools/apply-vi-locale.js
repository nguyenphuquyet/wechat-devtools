#!/usr/bin/env node
// tools/apply-vi-locale.js
//
// Adds Vietnamese to the renderer locale service and copies the generated
// dictionary next to it.
//
// The service is one of the hashed js/<hash>.js bundles. It is found by
// content, not by name, so the patch survives devtools version bumps. Every
// edit is idempotent.
//
// Usage: node tools/apply-vi-locale.js --app resources/app --dict res/locale/vi.js

const fs = require('fs');
const path = require('path');

function parseArgs(argv) {
    const out = {};
    for (let i = 0; i < argv.length; i++) {
        if (argv[i].startsWith('--')) out[argv[i].slice(2)] = argv[++i];
    }
    return out;
}

const args = parseArgs(process.argv.slice(2));
if (!args.app) {
    console.error('usage: node tools/apply-vi-locale.js --app <resources/app> [--dict res/locale/vi.js]');
    process.exit(1);
}

const appDir = path.resolve(args.app);
const jsDir = path.join(appDir, 'js');
const dictPath = path.resolve(args.dict || path.join(__dirname, '..', 'res', 'locale', 'vi.js'));

function findLocaleService() {
    const candidates = fs.readdirSync(jsDir)
        .filter((name) => /^[0-9a-f]+\.js$/i.test(name))
        .map((name) => path.join(jsDir, name));
    for (const file of candidates) {
        let text;
        try { text = fs.readFileSync(file, 'utf8'); } catch (e) { continue; }
        if (text.includes('supportedLanguages')
            && text.includes("const supportedLocales")
            && text.includes('getFormatedLocaleConfig')) {
            return { file, text };
        }
    }
    return null;
}

const found = findLocaleService();
if (!found) {
    console.error('locale service not found under', jsDir);
    process.exit(1);
}

let text = found.text;
const applied = [];

if (!text.includes("['zh', 'en', 'vi']")) {
    const next = text.replace(
        /const supportedLocales = \['zh', 'en'\];/,
        "const supportedLocales = ['zh', 'en', 'vi'];"
    );
    if (next === text) {
        console.error('could not patch supportedLocales');
        process.exit(1);
    }
    text = next;
    applied.push('supportedLocales');
}

if (!text.includes("l === 'vi'")) {
    const re = /if \(l === 'en'\) \{\s*config = require\('\.\/([0-9a-f]+)\.js'\)\.config;\s*\}\s*else \{/;
    const match = text.match(re);
    if (!match) {
        console.error('could not patch getFormatedLocaleConfig');
        process.exit(1);
    }
    const enHash = match[1];
    const replacement = [
        "if (l === 'en') {",
        `        config = require('./${enHash}.js').config;`,
        "    } else if (l === 'vi') {",
        `        config = Object.assign({}, require('./${enHash}.js').config, require('./vi-locale.js').config);`,
        '    } else {',
    ].join('\n');
    text = text.replace(re, replacement);
    applied.push('getFormatedLocaleConfig');
}

if (!text.includes("dec: 'Tiếng Việt'")) {
    const re = /{\s*dec: 'English',\s*locale: 'en',\s*},/;
    if (!re.test(text)) {
        console.error('could not patch supportedLanguages');
        process.exit(1);
    }
    text = text.replace(re, [
        '{',
        "                dec: 'English',",
        "                locale: 'en',",
        '            },',
        '            {',
        "                dec: 'Tiếng Việt',",
        "                locale: 'vi',",
        '            },',
    ].join('\n'));
    applied.push('supportedLanguages');
}

if (!text.includes("val === 'vi'")) {
    const next = text.replace(
        /moment\.locale\(val === 'zh' \? 'zh-cn' : 'en'\);/,
        "moment.locale(val === 'zh' ? 'zh-cn' : (val === 'vi' ? 'vi' : 'en'));"
    );
    if (next === text) {
        console.error('could not patch setMoment');
        process.exit(1);
    }
    text = next;
    applied.push('setMoment');
}

if (applied.length > 0) fs.writeFileSync(found.file, text);
else console.log('locale service already patched');

fs.copyFileSync(dictPath, path.join(jsDir, 'vi-locale.js'));

console.log(`locale service: ${path.relative(appDir, found.file)}`);
console.log(`patched: ${applied.length ? applied.join(', ') : '(nothing, already done)'}`);
console.log(`dictionary: js/vi-locale.js (${fs.statSync(dictPath).size} bytes)`);
