import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../models/app_release.dart';

class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static const _githubOwner = 'Brunin-13';
  static const _githubRepository = 'DLunaInjetados';
  static const _downloadTimeout = Duration(minutes: 5);
  static const _requestTimeout = Duration(seconds: 30);

  Uri get releasePageUrl => Uri.https(
    'github.com',
    '/$_githubOwner/$_githubRepository/releases/latest',
  );

  Uri _releaseAssetUrl(String assetName) {
    final escapedAssetName = assetName
        .split('/')
        .map(Uri.encodeComponent)
        .join('/');
    return Uri.https(
      'github.com',
      '/$_githubOwner/$_githubRepository/releases/latest/download/'
          '$escapedAssetName',
    );
  }

  Future<List<int>> _downloadBytes(Uri url) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(url).timeout(_requestTimeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'DLunaCalcados');
      request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Download falhou (HTTP ${response.statusCode}).',
          uri: url,
        );
      }
      return await response
          .fold<List<int>>(<int>[], (bytes, chunk) => bytes..addAll(chunk))
          .timeout(_requestTimeout);
    } finally {
      client.close(force: true);
    }
  }

  Future<AppRelease?> checkForUpdate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;

    final packageInfo = await PackageInfo.fromPlatform();
    final manifest = await _downloadBytes(_releaseAssetUrl('latest.json'));
    final decoded = jsonDecode(utf8.decode(manifest));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Arquivo de atualização inválido.');
    }

    final release = AppRelease.fromJson(decoded);
    return release.isNewerThan(int.tryParse(packageInfo.buildNumber) ?? 0)
        ? release
        : null;
  }

  Future<OpenResult> downloadAndOpenInstaller(
    AppRelease release, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError(
        'A instalação de APK só está disponível no Android.',
      );
    }

    final androidInfo = await DeviceInfoPlugin().androidInfo;
    final apkPath = release.apkPathFor(androidInfo.supportedAbis);
    final directory = await getTemporaryDirectory();
    final file = File(
      path.join(directory.path, 'producao-calcados-${release.buildNumber}.apk'),
    );
    final url = _releaseAssetUrl(apkPath);
    final client = HttpClient();
    IOSink? sink;

    try {
      final request = await client.getUrl(url).timeout(_downloadTimeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'DLunaCalcados');
      request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      final response = await request.close().timeout(_downloadTimeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Download do APK falhou (HTTP ${response.statusCode}).',
          uri: url,
        );
      }

      final totalBytes = response.contentLength;
      var receivedBytes = 0;
      sink = file.openWrite();
      await for (final chunk in response.timeout(_downloadTimeout)) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        onProgress(receivedBytes, totalBytes);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (receivedBytes < 4 || totalBytes >= 0 && receivedBytes != totalBytes) {
        throw const FormatException('O APK baixado está incompleto.');
      }
      final prefix = await file
          .openRead(0, 2)
          .fold<List<int>>(<int>[], (bytes, chunk) => bytes..addAll(chunk));
      if (prefix.length != 2 || prefix[0] != 0x50 || prefix[1] != 0x4b) {
        throw const FormatException('O arquivo baixado não é um APK válido.');
      }

      return await OpenFilex.open(
        file.path,
        type: 'application/vnd.android.package-archive',
      );
    } catch (_) {
      await sink?.close();
      if (await file.exists()) await file.delete();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}
