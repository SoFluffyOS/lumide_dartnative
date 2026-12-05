import 'dart:convert';

/// One line of `dn run --machine` output: an event, a response to a
/// request, or plain text such as build output.
sealed class MachineMessage {
  const MachineMessage();

  /// [line] as a message. The protocol wraps each message in brackets:
  /// `[{"event":"app.start","params":{…}}]`.
  static MachineMessage parse(String line) {
    final trimmed = line.trim();
    final looksLikeJson = trimmed.startsWith('[{') && trimmed.endsWith('}]');
    if (!looksLikeJson) {
      return MachineText(line);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException {
      return MachineText(line);
    }

    return switch (decoded) {
      [{'event': final String event} && final Map message] => MachineEvent(
          event,
          switch (message['params']) {
            final Map params => Map<String, Object?>.from(params),
            _ => const {},
          },
        ),
      [{'id': final num id} && final Map message] =>
        MachineResponse(id.toInt(), Map<String, Object?>.from(message)),
      _ => MachineText(line),
    };
  }
}

class MachineText extends MachineMessage {
  const MachineText(this.text);

  final String text;
}

class MachineEvent extends MachineMessage {
  const MachineEvent(this.event, this.params);

  /// Such as `app.started`.
  final String event;
  final Map<String, Object?> params;

  String? text(String key) => switch (params[key]) {
        final String value when value.isNotEmpty => value,
        _ => null,
      };
}

class MachineResponse extends MachineMessage {
  const MachineResponse(this.id, this.message);

  final int id;

  /// The whole response: `id`, and `result` or `error`.
  final Map<String, Object?> message;
}

/// A `dn run --machine` request as the line to write to its stdin.
String machineRequest(int id, String method, Map<String, Object?> params) {
  return '${jsonEncode([
        {'id': id, 'method': method, 'params': params},
      ])}\n';
}
