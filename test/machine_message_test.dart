import 'package:lumide_dartnative/lumide_dartnative.dart';
import 'package:test/test.dart';

void main() {
  group('MachineMessage', () {
    test('reads an event', () {
      final message = MachineMessage.parse(
        '[{"event":"app.debugPort","params":{"appId":"a1",'
        '"wsUri":"ws://127.0.0.1:50000/abc=/ws"}}]',
      );

      expect(message, isA<MachineEvent>());
      final event = message as MachineEvent;
      expect(event.event, 'app.debugPort');
      expect(event.text('wsUri'), 'ws://127.0.0.1:50000/abc=/ws');
      expect(event.text('missing'), isNull);
    });

    test('reads a response', () {
      final message = MachineMessage.parse(
        '[{"id":3,"result":{"code":0,"message":"Reloaded 2 libraries"}}]',
      );

      expect(message, isA<MachineResponse>());
      expect((message as MachineResponse).id, 3);
    });

    test('keeps build output and broken JSON as text', () {
      expect(
          MachineMessage.parse('Running Xcode build...'), isA<MachineText>());
      expect(MachineMessage.parse('[{"event":'), isA<MachineText>());
    });
  });

  test('machineRequest writes one bracketed line', () {
    expect(
      machineRequest(1, 'app.restart', {'appId': 'a1', 'fullRestart': true}),
      '[{"id":1,"method":"app.restart","params":'
      '{"appId":"a1","fullRestart":true}}]\n',
    );
  });

  group('MachineRequests', () {
    test('completes the request the response answers', () async {
      final requests = MachineRequests();
      final (firstId, first) = requests.create();
      final (secondId, second) = requests.create();

      expect(
        requests.complete(secondId, {
          'id': secondId,
          'result': {'code': 1, 'message': 'Reload rejected'},
        }),
        isTrue,
      );
      requests.complete(firstId, {
        'id': firstId,
        'result': {'code': 0}
      });

      expect((await first).isSuccess, isTrue);
      expect((await second).message, 'Reload rejected');
      expect(requests.complete(99, const {}), isFalse);
    });

    test('an error response fails the request', () async {
      final requests = MachineRequests();
      final (id, result) = requests.create();

      requests.complete(id, {'id': id, 'error': 'app not found'});

      expect((await result).isSuccess, isFalse);
      expect((await result).message, 'app not found');
    });

    test('cancels what is left when the app stops', () async {
      final requests = MachineRequests();
      final (_, result) = requests.create();

      requests.cancelAll();

      expect((await result).cancelled, isTrue);
    });
  });
}
