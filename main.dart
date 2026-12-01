import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:service_history_report/service_history_report.dart';
import 'package:web/web.dart' as web;

/// Browser entry point: pick a `data.xlsx` export, build the report, and
/// download the generated `Service History-*.xlsx`.
///
/// The heavy conversion runs in a dedicated Web Worker (compiled as
/// `service_history_worker.dart.js`) so the page stays responsive on large
/// files. If the worker cannot be started, the report falls back to the main
/// thread and the UI may freeze briefly.
void main() {
  final document = web.document;
  final fileInput = document.querySelector('#file') as web.HTMLInputElement;
  final button = document.querySelector('#generate') as web.HTMLButtonElement;
  final status = document.querySelector('#status') as web.HTMLElement;

  button.addEventListener(
    'click',
    ((web.Event _) {
      unawaited(_generate(fileInput, button, status));
    }).toJS,
  );
}

Future<void> _generate(
  web.HTMLInputElement fileInput,
  web.HTMLButtonElement button,
  web.HTMLElement status,
) async {
  final file = fileInput.files?.item(0);
  if (file == null) {
    status.textContent = 'Choose a data.xlsx export first.';
    return;
  }

  button.disabled = true;
  status.textContent = 'Reading ${file.name}...';

  final stopwatch = Stopwatch()..start();
  try {
    final buffer = (await file.arrayBuffer().toDart).toDart;
    status.textContent =
        'Building the report (large files may take a moment)...';

    final report = await buildServiceHistoryReport(buffer.asUint8List());
    stopwatch.stop();

    final name = serviceHistoryFileName(DateTime.now());
    _download(report.bytes, name);
    status.textContent = 'Read ${report.rowsRead} row(s), removed '
        '${report.dealerOwnedRemoved} $dealerOwnedStatus and '
        '${report.cancelledRemoved} cancelled, wrote ${report.rowsWritten} '
        'row(s) to $name in ${stopwatch.elapsedMilliseconds} ms.';
  } catch (error) {
    stopwatch.stop();
    status.textContent = 'Could not build the report: $error';
  } finally {
    button.disabled = false;
  }
}

void _download(List<int> bytes, String fileName) {
  final blob = web.Blob(
    [Uint8List.fromList(bytes).toJS].toJS,
    web.BlobPropertyBag(
      type: 'application/vnd.openxmlformats-officedocument'
          '.spreadsheetml.sheet',
    ),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor
    ..href = url
    ..download = fileName
    ..click();
  // Give the browser a moment to start the download before releasing the URL.
  Timer(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
}
