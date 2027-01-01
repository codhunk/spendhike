// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

Future<String> saveLedgerPdf(Uint8List bytes, String filename) async {
  return saveReportFile(bytes, filename, 'application/pdf');
}

Future<String> saveReportFile(Uint8List bytes, String filename, String mimeType) async {
  final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes], mimeType));
  final anchor = html.AnchorElement(href: url)..download = filename;
  anchor.click();
  html.Url.revokeObjectUrl(url);
  return filename;
}
