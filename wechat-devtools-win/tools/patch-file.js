#!/usr/bin/env node
// Replaces the `cat patch target > tmp` / `cmp -s -n` helpers used by the
// shell scripts. Supports prepend (default) and append mode and is idempotent.

const fs = require("fs");

function usage() {
    console.error("usage: patch-file.js [--prepend|--append] <target> <patch>");
    process.exit(1);
}

let mode = "prepend";
const args = process.argv.slice(2);
if (args[0] === "--prepend" || args[0] === "--append") {
    mode = args.shift().substring(2);
}
if (args.length !== 2) usage();

const [targetFile, patchFile] = args;

if (!fs.existsSync(targetFile)) {
    console.error(`${targetFile} does not exist`);
    process.exit(1);
}
if (!fs.existsSync(patchFile)) {
    console.error(`${patchFile} does not exist`);
    process.exit(1);
}

const target = fs.readFileSync(targetFile);
const patch = fs.readFileSync(patchFile);

const already = mode === "prepend"
    ? target.subarray(0, patch.length).equals(patch)
    : target.subarray(Math.max(0, target.length - patch.length)).equals(patch);

if (already) {
    console.log(`${targetFile} is already patched`);
    process.exit(0);
}

const result = mode === "prepend"
    ? Buffer.concat([patch, target])
    : Buffer.concat([target, patch]);

fs.writeFileSync(targetFile, result);
console.log(`${mode === "prepend" ? "prepended" : "appended"} ${patchFile} -> ${targetFile}`);
