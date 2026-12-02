#!/usr/bin/env node
// Windows port of tools/parse-config.js
// Keeps the upstream CLI contract: --get-electron-url, --get-devtools-version, ...
// Additional options used by the Windows pipeline: --get-sevenzip-mini, --get-sevenzip-full.

const args = process.argv.slice(2);
const { exit } = require("process");
const config = require("../conf/config.json");

const options = {
    '--arch': { type: 'string' },
    '--get-arch': { type: 'boolean' },
    '--get-electron-url': { type: 'boolean' },
    '--get-electron-version': { type: 'boolean' },
    '--get-node-version': { type: 'boolean' },
    '--get-compiler-prefix': { type: 'boolean' },
    '--get-compiler-version': { type: 'boolean' },
    '--get-devtools-url': { type: 'boolean' },
    '--get-devtools-version': { type: 'boolean' },
    '--get-sevenzip-mini': { type: 'boolean' },
    '--get-sevenzip-full': { type: 'boolean' },
};

const configArg = {
    arch: process.arch,
};

for (let i = 0; i < args.length; i++) {
    if (options[args[i]]) {
        if (options[args[i]].type === 'string') {
            i++;
            if (i < args.length) {
                if (args[i - 1] === '--arch') {
                    if (args[i] === 'x64' || args[i] === 'arm64') {
                        configArg.arch = args[i];
                    } else {
                        console.error(`Invalid value for option --arch: ${args[i]}`);
                        exit(1);
                    }
                }
            } else {
                console.error(`Missing value for option: ${args[i - 1]}`);
                exit(1);
            }
        } else if (options[args[i]].type === 'boolean') {
            configArg[args[i].substring(2)] = true;
        }
    }
}

function print(value) {
    console.log(value);
    exit(0);
}

// On Windows only x64 / arm64 exist.
if (configArg.arch !== 'x64' && configArg.arch !== 'arm64') {
    configArg.arch = 'x64';
}

const electronEntry = config.electron.urls[configArg.arch];
if (!electronEntry) {
    console.error(`No electron entry for arch ${configArg.arch}`);
    exit(1);
}

if (configArg['get-arch']) print(configArg.arch);
if (configArg['get-electron-url']) print(electronEntry.template.replace(/\${version}/g, electronEntry.version));
if (configArg['get-electron-version']) print(electronEntry.version);
if (configArg['get-node-version']) print(config.node.versions[configArg.arch]);
if (configArg['get-compiler-prefix']) print(config.compiler.template.replace(/\${version}/g, config.compiler.version));
if (configArg['get-compiler-version']) print(config.compiler.version);
if (configArg['get-devtools-url']) print(config.devtools.template.replace(/\${version}/g, config.devtools.version));
if (configArg['get-devtools-version']) print(config.devtools.version);
if (configArg['get-sevenzip-mini']) print(config.sevenZip.mini);
if (configArg['get-sevenzip-full']) print(config.sevenZip.full);

console.error(`Unknown option. Supported: ${Object.keys(options).join(', ')}`);
exit(1);
