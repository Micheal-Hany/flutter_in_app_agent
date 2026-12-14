import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_in_app_agent/flutter_in_app_agent.dart';

/// Collects what the agent does, redacted, for the Log and Traces tabs.
///
/// Two independent listeners on the agent's event stream:
///  * [AgentLogger] writes one line per event;
///  * [TraceRecorder] builds a tree per request.
/// Both redact before storing, so personal data in tool arguments never lands
/// in the log. Lines also go to `debugPrint` (your IDE console).
class ShopDiagnostics extends ChangeNotifier {
  ShopDiagnostics({this.maxLines = 500}) {
    logger = AgentLogger(sink: _onLine, includeArguments: true);
    recorder = TraceRecorder(onUpdate: (_) => notifyListeners());
  }

  final int maxLines;
  late final AgentLogger logger;
  late final TraceRecorder recorder;
  final List<String> _lines = <String>[];

  List<String> get lines => List<String>.unmodifiable(_lines);

  void attach(Stream<AgentEvent> events) {
    logger.attach(events);
    recorder.attach(events);
  }

  void clear() {
    _lines.clear();
    recorder.clear();
    notifyListeners();
  }

  /// Every trace as pretty JSON, newest last.
  String tracesAsJson() => const JsonEncoder.withIndent('  ').convert([
        for (final trace in recorder.traces) trace.toJson(),
      ]);

  void _onLine(String line) {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamped = '${two(now.hour)}:${two(now.minute)}:${two(now.second)} '
        '$line';
    debugPrint(stamped);
    _lines.add(stamped);
    if (_lines.length > maxLines) _lines.removeAt(0);
    notifyListeners();
  }

  @override
  void dispose() {
    logger.detach();
    recorder.detach();
    super.dispose();
  }
}
