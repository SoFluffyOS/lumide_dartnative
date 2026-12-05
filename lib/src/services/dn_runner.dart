import 'dart:async';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/constants.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/log_service.dart';
import 'package:lumide_dartnative/src/services/output_writer.dart';
import 'package:lumide_dartnative/src/services/process_hub.dart';
import 'package:lumide_dartnative/src/services/sdk_service.dart';

/// Runs `dn` commands with their output in the DartNative output channel.
class DnRunner {
  DnRunner(this.context, this.sdkService, this.processHub, this.logService);

  final LumideContext context;
  final SdkService sdkService;
  final ProcessHub processHub;
  final LogService logService;

  Future<LumideOutputChannel>? _channel;

  Future<LumideOutputChannel> channel() {
    return _channel ??= context.window
        .createOutputChannel(channelDartNative)
        .catchError((Object error) {
      _channel = null;
      throw error;
    });
  }

  /// Runs `dn` [arguments] in [workingDirectory], with cancellable progress
  /// titled [title], and reports a failure. Returns whether it succeeded.
  ///
  /// A [quiet] run neither reveals the output nor shows progress, and only
  /// speaks up when it fails.
  Future<bool> run(
    List<String> arguments, {
    required String title,
    String? workingDirectory,
    bool quiet = false,
  }) async {
    final output = await channel();
    if (!quiet) {
      await output.show(preserveFocus: true);
    }

    final executable = await sdkService.executable();
    await output.appendLine('> ${displayCommand(executableDn, arguments)}');
    if (workingDirectory != null) {
      await output.appendLine('  in $workingDirectory');
    }

    Future<int?> stream(LumideProgress? progress) => _stream(
          executable,
          arguments,
          workingDirectory: workingDirectory,
          output: output,
          progress: progress,
        );
    final exitCode = switch (quiet) {
      true => await stream(null),
      false => await context.window.withProgress<int?>(
          title: title,
          cancellable: true,
          task: stream,
        ),
    };

    if (exitCode == 0) {
      await output.appendLine('$title finished.\n');
      return true;
    }

    await output.appendLine(switch (exitCode) {
      null => '$title could not start.\n',
      _ => '$title failed with exit code $exitCode.\n',
    });
    final message = switch (exitCode) {
      null => '$title failed. ${SdkService.missingMessage}',
      _ => '$title failed. See the DartNative output for details.',
    };
    await context.window.showMessage(
      message,
      type: MessageType.error,
      title: pluginName,
    );
    return false;
  }

  Future<int?> _stream(
    String executable,
    List<String> arguments, {
    required String? workingDirectory,
    required LumideOutputChannel output,
    required LumideProgress? progress,
  }) async {
    final HostProcess process;
    try {
      process = await processHub.spawn(
        executable,
        arguments,
        workingDirectory: workingDirectory,
      );
    } catch (error) {
      logService.error('Could not start dn', error);
      await output.appendLine('[ERROR] Could not start dn.');
      return null;
    }

    final cancelListener = progress?.onCancel(
      () => unawaited(process.stop()),
    );
    final writer = OutputWriter(output);
    final forwarding = Future.wait([
      process.stdout.forEach(writer.add),
      process.stderr.forEach(writer.add),
    ]).then((_) => writer.close());
    try {
      final exitCode = await process.exitCode;
      await forwarding;
      return exitCode;
    } finally {
      cancelListener?.dispose();
    }
  }
}
