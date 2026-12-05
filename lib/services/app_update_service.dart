import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../models/app_release.dart';

/// Erro com uma mensagem já pronta para mostrar ao usuário.
class AppUpdateException implements Exception {
  final String mensagem;

  const AppUpdateException(this.mensagem);

  @override
  String toString() => mensagem;
}

/// Traduz erros de rede e de arquivo em um texto curto e útil na tela.
String mensagemDeErroDeAtualizacao(Object erro) {
  if (erro is AppUpdateException) return erro.mensagem;
  if (erro is FormatException) {
    return 'O arquivo baixado veio corrompido. Tente baixar novamente.';
  }
  if (erro is UnsupportedError) return erro.message ?? erro.toString();

  final texto = erro.toString().toLowerCase();
  bool contem(String trecho) => texto.contains(trecho);

  if (contem('connection closed') ||
      contem('connection reset') ||
      contem('socketexception') ||
      contem('failed host lookup') ||
      contem('network is unreachable') ||
      contem('handshake')) {
    return 'A conexão caiu durante o download. Verifique a internet e tente '
        'de novo: o download continua de onde parou.';
  }
  if (contem('timeout') || contem('tempo esgotado')) {
    return 'A conexão está lenta desta vez. Tente novamente em instantes.';
  }
  if (contem('http 404')) {
    return 'Ainda não há um APK publicado para esta versão.';
  }
  if (contem('http 50')) {
    return 'O GitHub está instável agora. Tente novamente em alguns minutos.';
  }
  return 'Não foi possível concluir a atualização. Tente novamente em '
      'instantes.';
}

class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static const _githubOwner = 'Brunin-13';
  static const _githubRepository = 'DLunaInjetados';
  static const _userAgent = 'DLunaCalcados';

  static const _downloadTimeout = Duration(minutes: 10);
  static const _requestTimeout = Duration(seconds: 30);
  static const _tentativas = 3;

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

  /// Baixa um arquivo pequeno (manifesto), repetindo se a conexão cair.
  Future<List<int>> _downloadBytes(Uri url) async {
    Object? ultimoErro;
    for (var tentativa = 1; tentativa <= _tentativas; tentativa++) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      try {
        final request = await client.getUrl(url).timeout(_requestTimeout);
        request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        request.headers.set(
          HttpHeaders.acceptHeader,
          'application/octet-stream',
        );
        final response = await request.close().timeout(_requestTimeout);
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException(
            'Download falhou (HTTP ${response.statusCode}).',
            uri: url,
          );
        }
        return await response
            .fold<List<int>>(<int>[], (bytes, chunk) => bytes..addAll(chunk))
            .timeout(_downloadTimeout);
      } catch (erro) {
        ultimoErro = erro;
        if (tentativa < _tentativas) {
          await Future<void>.delayed(Duration(seconds: tentativa));
        }
      } finally {
        client.close(force: true);
      }
    }
    throw ultimoErro ?? const AppUpdateException('Falha ao baixar.');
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
      throw const AppUpdateException(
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

    Object? ultimoErro;
    for (var tentativa = 1; tentativa <= _tentativas; tentativa++) {
      try {
        await _baixarArquivo(url, file, onProgress: onProgress);
        await _validarApk(file);
        return await OpenFilex.open(
          file.path,
          type: 'application/vnd.android.package-archive',
        );
      } catch (erro) {
        ultimoErro = erro;
        if (erro is HttpException && !_erroRecuperavel(erro)) rethrow;
        if (tentativa < _tentativas) {
          onProgress(await file.exists() ? await file.length() : 0, -1);
          await Future<void>.delayed(Duration(seconds: tentativa * 2));
        }
      }
    }

    if (await file.exists()) await file.delete();
    throw ultimoErro ?? const AppUpdateException('Falha ao baixar o APK.');
  }

  bool _erroRecuperavel(HttpException erro) {
    final codigo = erro.message;
    // 4xx (exceto timeout/limite) não melhora repetindo.
    return !(codigo.contains('HTTP 4') && !codigo.contains('HTTP 408'));
  }

  /// Baixa o APK em partes: se a conexão cair, a próxima tentativa continua
  /// do ponto onde parou usando o cabeçalho `Range`.
  Future<void> _baixarArquivo(
    Uri url,
    File destino, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    var existentes = await destino.exists() ? await destino.length() : 0;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    IOSink? sink;

    try {
      final request = await client.getUrl(url).timeout(_requestTimeout);
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      if (existentes > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existentes-');
      }

      final response = await request.close().timeout(_requestTimeout);
      final continuando = response.statusCode == HttpStatus.partialContent;
      if (response.statusCode != HttpStatus.ok && !continuando) {
        throw HttpException(
          'Download do APK falhou (HTTP ${response.statusCode}).',
          uri: url,
        );
      }
      if (!continuando) {
        existentes = 0;
        if (await destino.exists()) await destino.delete();
      }

      final tamanhoResposta = response.contentLength;
      final total = tamanhoResposta >= 0 ? existentes + tamanhoResposta : -1;
      var recebidos = existentes;
      onProgress(recebidos, total);

      sink = destino.openWrite(mode: FileMode.append);
      await for (final chunk in response.timeout(_downloadTimeout)) {
        sink.add(chunk);
        recebidos += chunk.length;
        onProgress(recebidos, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (total > 0 && recebidos != total) {
        throw const FormatException('O APK baixado está incompleto.');
      }
    } finally {
      await sink?.close();
      client.close(force: true);
    }
  }

  Future<void> _validarApk(File arquivo) async {
    if (!await arquivo.exists() || await arquivo.length() < 4) {
      throw const FormatException('O APK baixado está vazio.');
    }
    final prefixo = await arquivo
        .openRead(0, 2)
        .fold<List<int>>(<int>[], (bytes, chunk) => bytes..addAll(chunk));
    if (prefixo.length != 2 || prefixo[0] != 0x50 || prefixo[1] != 0x4b) {
      await arquivo.delete();
      throw const FormatException('O arquivo baixado não é um APK válido.');
    }
  }
}
