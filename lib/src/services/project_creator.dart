import 'dart:math' as math;

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/src/models/models.dart';
import 'package:lumide_dartnative/src/services/sdk_service.dart';

/// Runs `dn` with the arguments, in a folder, and returns its result.
typedef DnCommand = Future<ProcessResult> Function(
  List<String> arguments, {
  String? workingDirectory,
});

/// Creates projects with `dn create`, from the templates `plugin.yaml`
/// declares, as Lumide's New Project dialog asks. Works without a
/// workspace, as from the Welcome screen.
class ProjectCreator {
  const ProjectCreator(this._runDn, {required this.sdkVersion});

  final DnCommand _runDn;

  /// The installed SDK's version, or null when there is none.
  final Future<DnVersion?> Function() sdkVersion;

  /// How many of the tool's last lines a failure shows.
  static const _failureLines = 4;

  /// Has Lumide send the templates' requests here.
  void register(LumideProjects projects) {
    for (final template in DartNativeProjectTemplate.values) {
      projects.onCreate(template.id, create);
    }
  }

  Future<LumideProjectCreation> create(
    LumideProjectCreateRequest request,
  ) async {
    final template = DartNativeProjectTemplate.byId(request.templateId);
    if (template == null) {
      throw Exception('Unknown DartNative template ${request.templateId}.');
    }
    if (await sdkVersion() == null) {
      throw Exception(SdkService.missingMessage);
    }

    final ProcessResult result;
    try {
      result = await _runDn(
        template.createArgs(request),
        workingDirectory: request.parent,
      );
    } catch (_) {
      throw Exception(SdkService.missingMessage);
    }
    if (result.exitCode != 0) {
      throw Exception(failureOf(result));
    }

    return LumideProjectCreation(
      openFiles: [template.entryFile(request.packageName)],
    );
  }

  /// The last lines `dn create` printed, to explain a failure.
  static String failureOf(ProcessResult result) {
    final text = switch (result.stderr.trim()) {
      '' => result.stdout.trim(),
      final stderr => stderr,
    };
    if (text.isEmpty) {
      return 'dn create exited with ${result.exitCode}.';
    }

    final lines = text.split('\n');
    return lines.sublist(math.max(0, lines.length - _failureLines)).join('\n');
  }
}
