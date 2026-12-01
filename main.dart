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
  final nameInput =
      document.querySelector('#output-name') as web.HTMLInputElement;
  final button = document.querySelector('#generate') as web.HTMLButtonElement;
  final status = document.querySelector('#status') as web.HTMLElement;

  fileInput.addEventListener(
    'change',
    ((web.Event _) {
      final file = fileInput.files?.item(0);
      if (file != null && nameInput.value.trim().isEmpty) {
        nameInput.value = _suggestedName(file.name);
      }
    }).toJS,
  );

  button.addEventListener(
    'click',
    ((web.Event _) {
      unawaited(_generate(fileInput, nameInput, button, status));
    }).toJS,
  );
}

Future<void> _generate(
  web.HTMLInputElement fileInput,
  web.HTMLInputElement nameInput,
  web.HTMLButtonElement button,
  web.HTMLElement status,
) async {
  final file = fileInput.files?.item(0);
  if (file == null) {
    status.textContent = 'Choose a data.xlsx export first.';
    return;
  }

  final outputName = _normalizeOutputName(nameInput.value);
  nameInput.value = outputName;
  button.disabled = true;
  fileInput.disabled = true;
  nameInput.disabled = true;
  status.textContent = 'Reading ${file.name}...';

  final stopwatch = Stopwatch()..start();
  try {
    final buffer = (await file.arrayBuffer().toDart).toDart;
    status.textContent =
        'Building the report (large files may take a moment)...';

    final report = await buildServiceHistoryReport(buffer.asUint8List());
    stopwatch.stop();

    _download(report.bytes, outputName);
    status.textContent = 'Read ${report.rowsRead} row(s), removed '
        '${report.dealerOwnedRemoved} $dealerOwnedStatus and '
        '${report.cancelledRemoved} cancelled, wrote ${report.rowsWritten} '
        'row(s) to $outputName in ${stopwatch.elapsedMilliseconds} ms.';
  } catch (error) {
    stopwatch.stop();
    status.textContent = 'Could not build the report: $error';
  } finally {
    button.disabled = false;
    fileInput.disabled = false;
    nameInput.disabled = false;
  }
}

String _suggestedName(String inputName) {
  final base = inputName.replaceFirst(RegExp(r'\.[^.]+$'), '').trim();
  final safe = base.isEmpty ? 'Service History' : base;
  return '$safe - Service History.xlsx';
}

String _normalizeOutputName(String raw) {
  var name = raw.trim();
  if (name.isEmpty) name = serviceHistoryFileName(DateTime.now());
  name = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
  if (!name.toLowerCase().endsWith('.xlsx')) name = '$name.xlsx';
  return name;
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
