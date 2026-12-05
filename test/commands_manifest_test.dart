import 'dart:io';

import 'package:lumide_api/lumide_api.dart';
import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  final manifest = LumideManifest.fromYaml(
    File('plugin.yaml').readAsStringSync(),
  );

  test('plugin.yaml lists every command with its runtime title', () {
    final manifestTitles = {
      for (final command in manifest.commands) command.id: command.title,
    };

    expect(manifestTitles, dartNativeCommandTitles);
  });

  test('command titles are unique', () {
    final titles = dartNativeCommandTitles.values.toList();

    expect(titles.toSet().length, titles.length);
  });

  test('every onCommand activation names a command', () {
    for (final event in manifest.activationEvents) {
      if (!event.startsWith('onCommand:')) {
        continue;
      }
      expect(dartNativeCommandTitles, contains(event.substring(10)));
    }
  });

  test('every template activation names a template', () {
    final templates = {
      for (final template in DartNativeProjectTemplate.values) template.id,
    };
    for (final event in manifest.activationEvents) {
      if (!event.startsWith('onProjectTemplate:')) {
        continue;
      }
      expect(templates, contains(event.substring(18)));
    }
  });

  test('settings match the plugin defaults', () {
    final defaults = {
      for (final property in manifest.configuration)
        property.key: property.defaultValue,
    };

    expect(defaults, {
      confSdkPath: defaultSdkPath,
      confHotReloadOnSave: defaultHotReloadOnSave,
      confPubGetOnPubspecSave: defaultPubGetOnPubspecSave,
      confScanDevicesOnStartup: defaultScanDevicesOnStartup,
    });
  });

  test('the launch schema is valid JSON with the options the plugin reads', () {
    final schema = File('schemas/launch.schema.json').readAsStringSync();

    for (final key in ['app', 'target', 'mode', 'deviceId', 'dartDefines']) {
      expect(schema, contains('"$key"'));
    }
  });
}
