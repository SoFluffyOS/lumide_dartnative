import 'dart:async';
import 'dart:io';

import 'package:lumide_dartnative/lumide_dartnative.dart';

/// Errors nobody awaited would end the plugin process, taking every
/// DartNative feature with it, so they are logged instead.
void main() => runZonedGuarded(
      () => DartNativePlugin().run(),
      (error, stackTrace) =>
          stderr.writeln('[ERROR] Uncaught: $error\n$stackTrace'),
    );
