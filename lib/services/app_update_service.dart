import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' as cripto;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../models/app_release.dart';
import 'db_service.dart';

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
    if (erro.message.toLowerCase().contains('sha-256')) {
      return 'A atualização publicada não informa a assinatura do arquivo. '
          'Avise o administrador para publicar o manifesto correto.';
    }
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

  // O GitHub limita a velocidade por conexão; baixar o APK em 4 partes ao
  // mesmo tempo costuma ser bem mais rápido. Abaixo deste tamanho não vale a
  // pena dividir.
  static const _partesEmParalelo = 4;
  static const _tamanhoMinimoParaPartes = 5 * 1024 * 1024;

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
        await _validarApk(file, release);
        // Guarda uma cópia do banco antes de abrir o instalador. Se a versão
        // nova encontrar o banco ausente, ele é restaurado automaticamente.
        await DbService.instance.criarBackupAntesDeAtualizar();
        return await OpenFilex.open(
          file.path,
          type: 'application/vnd.android.package-archive',
        );
      } catch (erro) {
        ultimoErro = erro;
        // Arquivo que não bate com o publicado não melhora repetindo.
        if (erro is AppUpdateException) rethrow;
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

  /// Baixa o APK. Tenta primeiro em partes paralelas (mais rápido); se o
  /// servidor não colaborar, cai para uma conexão única com retomada.
  Future<void> _baixarArquivo(
    Uri url,
    File destino, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    final baixouEmPartes = await _baixarEmPartes(
      url,
      destino,
      onProgress: onProgress,
    );
    if (baixouEmPartes) return;

    if (await destino.exists()) await destino.delete();
    await _baixarArquivoUnico(url, destino, onProgress: onProgress);
  }

  /// Descobre o tamanho total do APK e se o servidor aceita `Range`.
  Future<int?> _descobrirTamanho(Uri url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      final request = await client.getUrl(url).timeout(_requestTimeout);
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode != HttpStatus.partialContent) return null;
      final contentRange = response.headers.value('content-range');
      final total = RegExp(r'/(\d+)$').firstMatch(contentRange ?? '')?.group(1);
      return int.tryParse(total ?? '');
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Divide o APK em [_partesEmParalelo] faixas e baixa todas ao mesmo tempo.
  /// Devolve `true` quando o arquivo final ficou completo.
  Future<bool> _baixarEmPartes(
    Uri url,
    File destino, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    final total = await _descobrirTamanho(url);
    if (total == null || total < _tamanhoMinimoParaPartes) return false;

    final partes = math.min(_partesEmParalelo, total);
    final tamanhoParte = (total / partes).ceil();
    final arquivos = List.generate(
      partes,
      (indice) => File('${destino.path}.parte$indice'),
    );

    try {
      if (await destino.exists()) await destino.delete();
      for (final arquivo in arquivos) {
        if (await arquivo.exists()) await arquivo.delete();
      }

      final recebidos = List<int>.filled(partes, 0);
      await Future.wait([
        for (var indice = 0; indice < partes; indice++)
          _baixarParte(
            url,
            arquivos[indice],
            inicio: indice * tamanhoParte,
            fim: math.min(total, (indice + 1) * tamanhoParte) - 1,
            onBytes: (bytes) {
              recebidos[indice] = bytes;
              final soma = recebidos.fold<int>(0, (a, b) => a + b);
              onProgress(soma, total);
            },
          ),
      ]);

      final sink = destino.openWrite();
      try {
        for (final arquivo in arquivos) {
          await sink.addStream(arquivo.openRead());
        }
      } finally {
        await sink.close();
      }

      if (await destino.length() != total) {
        throw const FormatException('O APK baixado está incompleto.');
      }
      return true;
    } catch (_) {
      // Qualquer falha aqui é recuperável: limpa e tenta a via normal.
      try {
        if (await destino.exists()) await destino.delete();
      } catch (_) {}
      return false;
    } finally {
      for (final arquivo in arquivos) {
        try {
          if (await arquivo.exists()) await arquivo.delete();
        } catch (_) {
          // A pasta temporária é limpa pelo sistema.
        }
      }
    }
  }

  /// Baixa uma faixa do APK, retomando de onde parou se a conexão cair.
  Future<void> _baixarParte(
    Uri url,
    File arquivo, {
    required int inicio,
    required int fim,
    required void Function(int bytes) onBytes,
  }) async {
    final esperado = fim - inicio + 1;
    var baixados = await arquivo.exists() ? await arquivo.length() : 0;
    onBytes(baixados);
    Object? ultimoErro;

    for (var tentativa = 1; tentativa <= _tentativas; tentativa++) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      IOSink? sink;
      try {
        if (baixados > esperado) {
          await arquivo.delete();
          baixados = 0;
          onBytes(0);
        }
        if (baixados == esperado) return;

        final request = await client.getUrl(url).timeout(_requestTimeout);
        request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        request.headers.set(
          HttpHeaders.acceptHeader,
          'application/octet-stream',
        );
        request.headers.set(
          HttpHeaders.rangeHeader,
          'bytes=${inicio + baixados}-$fim',
        );

        final response = await request.close().timeout(_requestTimeout);
        if (response.statusCode != HttpStatus.partialContent) {
          throw HttpException(
            'Download da parte falhou (HTTP ${response.statusCode}).',
            uri: url,
          );
        }

        sink = arquivo.openWrite(mode: FileMode.append);
        await for (final chunk in response.timeout(_downloadTimeout)) {
          sink.add(chunk);
          baixados += chunk.length;
          onBytes(baixados);
        }
        await sink.flush();
        await sink.close();
        sink = null;

        if (baixados != esperado) {
          throw const FormatException('Parte do APK incompleta.');
        }
        return;
      } catch (erro) {
        ultimoErro = erro;
        await sink?.close();
        sink = null;
        baixados = await arquivo.exists() ? await arquivo.length() : 0;
        onBytes(baixados);
        if (tentativa < _tentativas) {
          await Future<void>.delayed(Duration(seconds: tentativa));
        }
      } finally {
        client.close(force: true);
      }
    }

    throw ultimoErro ?? const AppUpdateException('Falha ao baixar o APK.');
  }

  /// Baixa o APK em uma conexão só: se a conexão cair, a próxima tentativa
  /// continua do ponto onde parou usando o cabeçalho `Range`.
  Future<void> _baixarArquivoUnico(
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

  Future<void> _validarApk(File arquivo, AppRelease release) async {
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

    // A conferência do SHA-256 é o que separa "baixou um APK" de "baixou o
    // APK que o administrador publicou". Sem ela, uma resposta adulterada (ou
    // um arquivo trocado no lançamento) passaria só por começar com "PK".
    final digest = await cripto.sha256.bind(arquivo.openRead()).first;
    if (!release.confereSha256(digest.toString())) {
      await arquivo.delete();
      throw const AppUpdateException(
        'O APK baixado não corresponde ao arquivo publicado. A instalação '
        'foi cancelada; tente de novo ou baixe pelo site de releases.',
      );
    }
  }
}
