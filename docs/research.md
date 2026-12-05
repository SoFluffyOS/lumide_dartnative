# DartNative research

Checked on 2026-12-05 against DartNative 1.10.1 (`dn` installed with the official installer into a throwaway home), the docs at dartnative.com/docs and github.com/DartNative/dartnative.

## CLI facts

- **`dn` is a fork of the Flutter tool.** The SDK in `~/zero` is laid out like a Flutter checkout (`bin/dn`, `bin/flutter`, `bin/dart`, `packages/flutter_tools`, `bin/cache/`). `bin/dn` and `bin/flutter` are the same script. Windows ships `dn.bat`.
- **The installer** downloads `https://cdn.dartnative.com/dn_infra/sdk/latest/dn-sdk.tar.gz` (SHA-256 next to it), unpacks it to `$DN_INSTALL_DIR` or `~/zero`, and adds `~/zero/bin` to the login shell profile. It needs `curl`, `tar` and `git`. The first `dn` run downloads the Dart SDK and engine (~750 MB in all).
- **`zero/bin` also holds a `flutter` and a `dart`.** When no other Flutter is on `PATH`, the installer puts `zero/bin` first, so `flutter` means DartNative's.
- **Version:** `dn --version` prints `DartNative 1.10.1 • channel stable • https://cdn.dartnative.com`, then framework, engine and `Tools • Dart 3.12.2 • DevTools 2.57.0`. `dn --version --machine` prints Flutter's JSON (`frameworkVersion: 3.45.0-0.1.pre`, `dartSdkVersion`, `flutterRoot`), without the DartNative release.
- **Releases:** `dn releases` prints a table (`Release  Date  State`), states `available`, `not recommended: <reason>`, `no longer available`, and marks `← in use` and `← "dn downgrade" returns here`. `dn use <release> [--force]`, `dn upgrade [--force] [--verify-only]`, `dn downgrade [--no-prompt]`. No JSON mode.
- **License:** `dn config --license-key <dnk_…>` stores the key in dn's config (an empty string clears it). Every output masks it (`dnk_fa…34`). `dn config --machine` prints the settings as JSON, the key masked. The key is not checked when set. `dn run --dart-define=DN_LICENSE_KEY=…` overrides it per run. Without a key, official demos run on a free trial (`dn trial` shows its state).
- **Projects:** `dn create <dir>` with `-t app|package|plugin`, `-e` (empty app), `--org`, `--description`, `--project-name`, `--platforms ios,android`, `--[no-]pub`. No license needed. Apps depend on `dartnative`, `dartnative_ios`, `dartnative_android`; packages and plugins on `dartnative`. The pubspec has a top-level `dartnative:` section and no `flutter:` one. `dn pub get` writes `dn_plugins.lock`. `dn create` writes `.vscode/settings.json` with `dart.runPubGetOnPubspecChanges: never`, since plain pub cannot resolve DartNative packages (they come from the SDK's `bin/cache/pkg`).
- **Packages:** `dn pub get|add|remove|upgrade|outdated|…`, as `flutter pub`.
- **Devices:** `dn devices --machine` prints Flutter's device JSON (`id`, `name`, `targetPlatform`, `emulator`, `sdk`, `capabilities.hotReload|hotRestart|startPaused`). iOS and Android only; web and desktop are turned off. `dn emulators [--launch <id>]`.
- **Daemon:** `dn daemon` (hidden) speaks the Flutter daemon protocol 0.6.1 (`device.getDevices`, `device.enable` for add/remove events, `emulator.*`).
- **Run:** `dn run --machine -d <id> [--debug|--profile|--release] [-t lib/main.dart] [--flavor] [--dart-define] [--start-paused] [--pid-file]` speaks Flutter's machine protocol: `app.start`, `app.debugPort` (`wsUri`), `app.devTools`, `app.started`, `app.log`, `app.progress`, `app.stop`; requests `app.restart {appId, fullRestart, pause, reason}` and `app.stop` over stdin. When stdin closes, the run stops its app and exits, so a Lumide that goes away takes its runs with it. In a terminal, `r` is hot reload and `R` hot restart. A device id that matches nothing fails with plain text and a non-zero exit.
- **Tests:** `dn test [--machine] [--name] [--plain-name] [--coverage]` runs `package:test` tests on the computer, no device. `--machine` prints the test JSON reporter, after one plain banner line.
- **Logs:** Swift, Kotlin and Dart logs (`dnLog`, `print`) all reach `dn run`'s output.

## Feature map

| lumide_flutter feature | DartNative | Why |
| --- | --- | --- |
| SDK detection, version in the status bar | ✅ Built | `~/zero/bin/dn`, `PATH`, or a `dartnative.sdkPath` setting; version from `dn --version` |
| Doctor, upgrade, downgrade, switch release | ✅ Built | `dn doctor`, `dn upgrade`, `dn downgrade --no-prompt`, `dn releases` + `dn use` |
| License key | ✅ Built | Input box (password), `dn config --license-key`; status from `dn config --machine` |
| Pub get / upgrade / outdated, clean | ✅ Built | `dn pub …`, `dn clean` |
| Pub get on pubspec save | ✅ Built | `dn pub get`, only in DartNative packages |
| Device list and picker | ✅ Built | `dn devices --machine` (refresh on demand) |
| Run / debug from the Run controls | ✅ Built | `dn run --machine` |
| Hot reload on save, hot reload, hot restart | ✅ Built | `app.restart` over stdin |
| Debugger | ✅ Built | VM service from `app.debugPort` |
| DevTools in the browser | ✅ Built | `app.devTools` URI plus the VM service |
| Project templates | ✅ Built | `dn create`, no license needed |
| Tests in the Tests pane | ✅ Built | `dn test --machine` |
| Live device add/remove | Later | `dn daemon` with `device.enable` events |
| Emulator and simulator start | Later | `dn emulators --launch`; needs a device to test against |
| Attach | Later | `dn attach` exists; same protocol |
| SDK Manager provider (install from Lumide) | Later | The SDK is a git checkout that `dn upgrade`/`dn use` changes in place and that downloads its engine on first run, so a host-managed archive install fits badly |
| Widget inspector, widget preview, performance overlay | ❌ | DartNative draws platform views, not Flutter widgets; the closed framework does not expose Flutter's inspector extensions |
| Raccoon views | ❌ | iOS and Android devices only |
| Web and desktop targets | ❌ | Turned off in dn |
| CodePush (`dn release`, `dn patch`, `dn withdraw`) | Later | Paid plans; needs an account to test |

## Open questions

- **License key on the command line.** `dn config --license-key` is the only way dn takes the key, so it shows briefly in the process list while it is stored. Could dn read it from stdin or an environment variable instead?
- **Windows** is untested: `dn.bat` is found in `%USERPROFILE%\zero\bin` (or `C:\zero\bin` for user names with spaces).
- **Start paused.** iOS devices report `startPaused: false`, so debug runs start running and breakpoints apply once the debugger attaches. Breakpoints in code that runs at launch can be missed.
- **Main isolate name.** The debugger picks the isolate named `main`, else the first one; not checked on a device.
