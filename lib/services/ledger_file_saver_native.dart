import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const _androidFileSaver = MethodChannel('spendhike/file_saver');

Future<String> saveLedgerPdf(Uint8List bytes, String filename) async {
  return saveReportFile(bytes, filename, 'application/pdf');
}

Future<String> saveReportFile(Uint8List bytes, String filename, String mimeType) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    final savedPath = await _androidFileSaver.invokeMethod<String>(
      'saveReportFile',
      {'bytes': bytes, 'filename': filename, 'mimeType': mimeType},
    );
    if (savedPath == null) {
      throw StateError('Android did not return the saved file location');
    }
    return savedPath;
  }

  Directory directory;
  try {
    directory = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  } catch (_) {
    directory = await getApplicationDocumentsDirectory();
  }
  final file = File('${directory.path}/$filename');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
