import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:biblepresenter/server.dart';
import 'package:biblepresenter/slide_renderer.dart';

void main() {

  test('GET and HEAD /dlna/<file> serve DLNA headers for JPEG and PNG slides',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('bp_dlna_srv_test_');
    final receivePort = ReceivePort();
    Isolate? isolate;
    try {
      isolate = await Isolate.spawn(
          startServer, [tempDir.path, receivePort.sendPort]);
      final msg = await receivePort.first.timeout(const Duration(seconds: 5))
          as Map;
      final port = msg['port'] as int;
      final warmPort = msg['warmPort'] as SendPort;

      SlideRenderer.uploadDirPath = tempDir.path;
      SlideRenderer.deviceIp = '127.0.0.1';
      SlideRenderer.serverPort = port;
      SlideRenderer.warmPort = warmPort;
      SlideRenderer.resetSlideCounter();

      final jpgBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02]);
      final pngBytes = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

      final jpgUrl = await SlideRenderer.publish(jpgBytes, stable: false);
      final pngUrl = await SlideRenderer.publish(pngBytes, stable: false);
      expect(jpgUrl, isNotNull);
      expect(pngUrl, isNotNull);
      expect(jpgUrl, isNot(equals(pngUrl)));
      expect(jpgUrl, endsWith('/dlna/slide_1.jpg'));
      expect(pngUrl, endsWith('/dlna/slide_2.png'));

      final jpgHead = await http.head(Uri.parse(jpgUrl!));
      expect(jpgHead.statusCode, 200);
      expect(jpgHead.bodyBytes, isEmpty);
      expect(jpgHead.headers['content-type'], 'image/jpeg');
      expect(jpgHead.headers['content-length'], '${jpgBytes.length}');
      expect(jpgHead.headers['accept-ranges'], 'bytes');
      expect(jpgHead.headers['transfermode.dlna.org'], 'Interactive');
      expect(
        jpgHead.headers['contentfeatures.dlna.org'],
        contains('DLNA.ORG_PN=JPEG_LRG'),
      );

      final jpgGet = await http.get(Uri.parse(jpgUrl));
      expect(jpgGet.statusCode, 200);
      expect(jpgGet.bodyBytes, equals(jpgBytes));
      expect(jpgGet.headers['transfermode.dlna.org'], 'Interactive');

      final pngHead = await http.head(Uri.parse(pngUrl!));
      expect(pngHead.statusCode, 200);
      expect(pngHead.bodyBytes, isEmpty);
      expect(pngHead.headers['content-type'], 'image/png');
      expect(pngHead.headers['content-length'], '${pngBytes.length}');
      expect(pngHead.headers['transfermode.dlna.org'], 'Interactive');
      expect(
        pngHead.headers['contentfeatures.dlna.org'],
        contains('DLNA.ORG_PN=PNG_LRG'),
      );
    } finally {
      SlideRenderer.warmPort = null;
      receivePort.close();
      isolate?.kill(priority: Isolate.immediate);
      await tempDir.delete(recursive: true);
    }
  });
}
