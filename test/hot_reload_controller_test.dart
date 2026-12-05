import 'dart:async';

import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  late List<Completer<MachineResult>> pending;
  late List<bool> sent;
  late List<(bool fullRestart, bool quiet)> reported;
  late HotReloadController controller;

  setUp(() {
    pending = [];
    sent = [];
    reported = [];
    controller = HotReloadController(
      send: ({required fullRestart}) {
        sent.add(fullRestart);
        final completer = Completer<MachineResult>();
        pending.add(completer);
        return completer.future;
      },
      onResult: (result, {required fullRestart, required quiet}) =>
          reported.add((fullRestart, quiet)),
      debounce: const Duration(milliseconds: 10),
    );
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  const ok = MachineResult(code: 0, message: '');

  test('sends one request at a time', () async {
    final reload = controller.reload();
    final restart = controller.restart();
    await settle();

    expect(sent, [false]);
    pending.first.complete(ok);
    await reload;
    await settle();
    expect(sent, [false, true]);
    pending.last.complete(ok);
    await restart;
  });

  test('a reload asked for while another waits joins it', () async {
    final running = controller.reload();
    await settle();
    final waiting = controller.reload();
    final joined = controller.reload();
    pending.first.complete(ok);
    await running;
    await settle();
    pending.last.complete(ok);

    expect(identical(await waiting, await joined), isTrue);
    expect(sent, [false, false]);
  });

  test('a joined reload is loud when anyone asked out loud', () async {
    final running = controller.reload();
    await settle();
    unawaited(controller.reload(quiet: true));
    final loud = controller.reload();
    pending.first.complete(ok);
    await running;
    await settle();
    pending.last.complete(ok);
    await loud;

    expect(reported.last, (false, false));
  });

  test('debounces scheduled reloads into one quiet reload', () async {
    controller
      ..scheduleReload()
      ..scheduleReload()
      ..scheduleReload();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    pending.single.complete(ok);
    await settle();

    expect(sent, [false]);
    expect(reported.single, (false, true));
  });

  test('a restart drops a scheduled reload', () async {
    controller.scheduleReload();
    final restart = controller.restart();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    pending.single.complete(ok);
    await restart;

    expect(sent, [true]);
  });

  test('a send that throws becomes a failed result', () async {
    final failing = HotReloadController(
      send: ({required fullRestart}) => throw StateError('gone'),
    );

    final result = await failing.reload();

    expect(result.isSuccess, isFalse);
    expect(result.message, contains('gone'));
  });
}
