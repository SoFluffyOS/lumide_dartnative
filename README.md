# lumide_dartnative

[![pub package](https://img.shields.io/pub/v/lumide_dartnative.svg)](https://pub.dev/packages/lumide_dartnative) [![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT) [![Powered by SoFluffy](https://img.shields.io/badge/Powered%20by-SoFluffy-orange)](https://sofluffy.io)

[DartNative](https://dartnative.com) support for [Lumide IDE](https://lumide.dev).

## Highlights

- Run DartNative apps on a device or simulator from Lumide's Run controls.
- Hot reload on save, plus Hot Reload and Hot Restart in the toolbar.
- Debug apps: breakpoints, conditions, logpoints, stepping, variables, and evaluation.
- Open DevTools on a running app.
- Run tests in the Tests pane, and rerun one test or a failed group.
- `dn pub get` when you save a `pubspec.yaml`.
- Create apps, packages and plugins from Lumide's New Project dialog.
- Switch releases, upgrade, downgrade, run `dn doctor`, and store your license key.

## Requirements

Lumide 0.25.0 and later.

Install the DartNative SDK:

```sh
curl -fsSL https://cdn.dartnative.com/install.sh | sh
```

The plugin finds `dn` in `~/zero/bin`, the installer's folder, or on your `PATH`. Somewhere else? Set `dartnative.sdkPath` to the SDK folder.

## Commands

Use the Command Palette (`Cmd+Shift+P` / `Ctrl+Shift+P`), or click the DartNative item in the status bar.

| Command | Purpose |
| --- | --- |
| `dartnative.run` / `dartnative.debug` | Run an app, or run it in the debugger |
| `dartnative.stop` | Stop a running app |
| `dartnative.hotReload` / `dartnative.hotRestart` | Hot reload or hot restart a running app |
| `dartnative.selectDevice` | Pick the device apps run on |
| `dartnative.openDevTools` | Open DevTools on a running app |
| `dartnative.test` / `dartnative.testFile` | Run a project's tests, or the open file's |
| `dartnative.pub.get` / `dartnative.pub.upgrade` / `dartnative.pub.outdated` | Run `dn pub` in a project |
| `dartnative.clean` | Run `dn clean` |
| `dartnative.doctor` | Run `dn doctor -v` |
| `dartnative.switchRelease` | Pick a release from `dn releases` and switch to it |
| `dartnative.upgrade` / `dartnative.downgrade` | Upgrade the SDK, or go back to the release you used before |
| `dartnative.setLicenseKey` / `dartnative.clearLicenseKey` | Store or remove your license key |
| `dartnative.trial` | Show the free trial's state |

## Running apps

Each app shows in the Run controls. Pick a device in the device picker, choose a build mode, and press **Run**. Logs go to a **DartNative Run** output channel per app.

To change how an app runs, add an entry to `.sofluffy/lumide/launch.json`:

```json
{
  "name": "Dev flavor",
  "provider": "lumide_dartnative.dartnative",
  "config": {
    "app": "${workspaceFolder}",
    "target": "lib/main_dev.dart",
    "mode": "debug",
    "flavor": "dev",
    "deviceId": "00008110-000000000000001E",
    "dartDefines": { "API_URL": "https://staging.example.com" },
    "args": ["--verbose"]
  }
}
```

Leave out `deviceId` to use the device picked in the Run controls.

## Debugging

Click **Debug** in the Run controls, or run **DartNative: Debug**. The debugger attaches once the app runs, and keeps your breakpoints across hot restarts. Code that runs before it attaches, such as the start of `main`, is not stopped in.

One app is debugged at a time.

## License key

Run **DartNative: Set License Key** and paste your key. The plugin stores it with `dn config --license-key`, in DartNative's own settings. It is never written to Lumide's settings, its output, or its logs.

`dn` only takes the key on its command line, so it is briefly visible in the process list while it's stored.

Set License Key needs `dn` at a known path: the default `~/zero` install, or the SDK set in `dartnative.sdkPath`. A `dn` found only on your `PATH` is not enough.

## Settings

| Setting | Default | Purpose |
| --- | --- | --- |
| `dartnative.sdkPath` | `""` | The SDK folder. Empty looks in `~/zero` and on your `PATH` |
| `dartnative.hotReloadOnSave` | `true` | Hot reload running apps when a Dart file is saved |
| `dartnative.pubGetOnPubspecSave` | `true` | Run `dn pub get` when a DartNative `pubspec.yaml` is saved |
| `dartnative.scanDevicesOnStartup` | `true` | Look for devices when a DartNative project opens |

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

The DartNative logo in `assets/` belongs to Presence Network Inc., from the [DartNative repository](https://github.com/DartNative/dartnative), and identifies DartNative in Lumide.

---

Built with ❤️ by [SoFluffy](https://sofluffy.io).

## Happy Coding 🦊
