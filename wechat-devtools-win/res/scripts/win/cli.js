(() => {
    // Windows variant of res/scripts/cli.js.
    // Keeps the upstream behaviour: normalise the user data path so that the
    // CLI and the patched IDE agree on <data dir>\app, and route `--cli`
    // spawns through our launcher instead of the Electron binary.
    process.argv[0] = 'wechat-devtools-cli'

    if (process.argv[2] === '--electron') {
        process.argv.splice(1, 0, '.')
    }

    const os = require('os')
    const path = require('path')

    const configDir = process.env.WECHAT_DEVTOOLS_DATA_DIR
        || path.join(process.env.LOCALAPPDATA || os.homedir(), 'wechat-devtools')

    const toPosix = (value) => String(value).replace(/\\/g, '/')

    Object.defineProperty(global, 'userDirPath', {
        set: function (value) {
            const normalized = toPosix(value)
            // The CLI builds its user dir the Windows way:
            //   <USERPROFILE>/AppData/Local/<app>/User Data/<productHash>/Default
            // The patched IDE stores everything in <data dir>/app and writes
            // .cli/.ide/.ide-status into <data dir>/app/Default (see the IDE's
            // CliService), so collapse the hash and keep only the profile.
            // On Windows the data dir itself lives under AppData/Local, which
            // is why the leading <app> segment has to be dropped as well.
            if (normalized.includes('AppData/Local')) {
                value = path.normalize(
                    normalized
                        .replace(/^.*\/AppData\/Local\/[^/]+/, toPosix(configDir))
                        .replace(/User Data\/(?:[^/]+\/)?/, 'app/')
                )
            } else if (normalized.includes('/User Data/')) {
                value = path.join(configDir, 'app')
            }
            this._userDirPath = value
        },
        get: function () {
            return this._userDirPath
        }
    })

    // appPath: the IDE passes something like "<install>\_______.exe"
    Object.defineProperty(global, 'appPath', {
        set: function (value) {
            if (typeof value === 'string' && value.toLowerCase().includes('.exe')) {
                value = value.replace(/\.exe$/i, '')
            }
            this._appPath = value
        },
        get: function () {
            return this._appPath
        }
    })

    // When the IDE is started by the CLI (--cli), spawn our launcher so that
    // APPDATA/USERPROFILE are prepared exactly like a manual start.
    const childProcess = require('child_process')
    const originalSpawn = childProcess.spawn
    const launcher = process.env.WECHAT_DEVTOOLS_DIR
        ? path.join(process.env.WECHAT_DEVTOOLS_DIR, '..', 'bin', 'wechat-devtools.cmd')
        : ''
    const comspec = process.env.ComSpec || 'cmd.exe'

    childProcess.spawn = function (command, args, options) {
        if (launcher &&
            path.resolve(command).toLowerCase() === path.resolve(process.execPath).toLowerCase() &&
            Array.isArray(args) && args.includes('--cli')) {
            args = ['/c', launcher].concat(args)
            command = comspec
        }
        return originalSpawn.call(this, command, args, options)
    }
})();
