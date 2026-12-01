import 'dart:js_interop';
import 'dart:typed_data';

import 'package:service_history_report/service_history_report.dart';
import 'package:web/web.dart' as web;

@JS('self')
external web.DedicatedWorkerGlobalScope get _scope;

/// Dedicated web worker: receives a transferred [ByteBuffer] (the raw export),
/// runs the full report pipeline, and posts back counts plus the workbook.
///
/// Compiled separately to `web/service_history_worker.dart.js` and loaded by
/// [runInBackground] in `convert_web.dart`.
void main() {
  final scope = _scope;
  scope.onmessage = ((web.MessageEvent event) {
    final buffer = (event.data as JSArrayBuffer).toDart;
    final input = buffer.asUint8List();
    try {
      final report = convertServiceHistory(input);
      final bytes = Uint8List.fromList(report.bytes).buffer.toJS;
      final response = <String, JSAny?>{
        'rowsRead': report.rowsRead.toJS,
        'dealerOwnedRemoved': report.dealerOwnedRemoved.toJS,
        'cancelledRemoved': report.cancelledRemoved.toJS,
        'rowsWritten': report.rowsWritten.toJS,
        'bytes': bytes,
      }.jsify()!;
      scope.postMessage(response, [bytes].toJS);
    } catch (error, stack) {
      scope.postMessage(
        <String, JSAny?>{
          'error': '$error\n$stack'.toJS,
        }.jsify(),
      );
    }
  }).toJS;
}
