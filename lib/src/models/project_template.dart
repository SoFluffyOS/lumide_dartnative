import 'package:lumide_api/lumide_api.dart';

/// The project templates `plugin.yaml` declares, by id.
enum DartNativeProjectTemplate {
  app('dartnative.app', ['--template', 'app'], hasPlatforms: true),
  empty('dartnative.empty', ['--empty'], hasPlatforms: true),
  package('dartnative.package', ['--template', 'package']),
  plugin('dartnative.plugin', ['--template', 'plugin'], hasPlatforms: true);

  const DartNativeProjectTemplate(
    this.id,
    this.templateArgs, {
    this.hasPlatforms = false,
  });

  /// The template's id in `plugin.yaml`.
  final String id;

  /// What `dn create` is told about the kind of project.
  final List<String> templateArgs;

  /// Whether the template has iOS and Android folders to choose from.
  final bool hasPlatforms;

  static DartNativeProjectTemplate? byId(String id) {
    for (final template in values) {
      if (template.id == id) {
        return template;
      }
    }

    return null;
  }

  /// The arguments of `dn create` for [request], run in its parent folder.
  /// Only the fields this template declares are read.
  List<String> createArgs(LumideProjectCreateRequest request) {
    final platforms = switch (hasPlatforms) {
      true => request.choices('platforms'),
      false => const <String>[],
    };
    final org = switch (hasPlatforms) {
      true => request.text('org').trim(),
      false => '',
    };
    final description = request.text('description').trim();
    final getsPackages = switch (request.values['pub']) {
      final bool flag => flag,
      _ => true,
    };

    return [
      'create',
      ...templateArgs,
      if (platforms.isNotEmpty) ...['--platforms', platforms.join(',')],
      if (org.isNotEmpty) ...['--org', org],
      if (description.isNotEmpty) ...['--description', description],
      if (!getsPackages) '--no-pub',
      '--project-name',
      request.packageName,
      request.name,
    ];
  }

  /// The file to open once the project is created, relative to it, for the
  /// package [name].
  String entryFile(String name) => switch (this) {
        app || empty => 'lib/main.dart',
        package || plugin => 'lib/$name.dart',
      };
}
