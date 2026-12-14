import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/log_seguro.dart';

/// Arquivo encontrado na pasta temporária do aplicativo.
class ArquivoCache {
  const ArquivoCache({
    required this.caminho,
    required this.bytes,
    required this.modificadoEm,
  });

  final String caminho;
  final int bytes;
  final DateTime modificadoEm;

  String get nome => p.basename(caminho);
}

/// Mede e limpa os arquivos temporários criados pelo próprio aplicativo.
///
/// O sistema pode apagar a pasta temporária sozinho, mas isso não é garantido
/// no Android. Fotos de leitura de caderno e APKs de atualização ficam ali e,
/// sem manutenção, ocupam centenas de megabytes. Só entram na limpeza arquivos
/// com prefixos conhecidos do app; nada de outras pastas ou plugins.
class CacheLocalService {
  CacheLocalService._();

  static final CacheLocalService instance = CacheLocalService._();

  static const Duration idadeParaLimpar = Duration(hours: 24);

  /// Prefixos/sufixos de arquivos que o app cria em `getTemporaryDirectory()`.
  static const List<String> _prefixos = [
    'configuracao_',
    'producao-calcados-',
    'image_picker_',
    'flutter_image_picker_',
  ];

  static bool _conhecido(String nome) {
    final minusculo = nome.toLowerCase();
    if (_prefixos.any(minusculo.startsWith)) return true;
    if (minusculo.endsWith('.parte') || minusculo.contains('.parte')) {
      return true;
    }
    return false;
  }

  Future<Directory?> _pasta() async {
    try {
      return await getTemporaryDirectory();
    } catch (erro) {
      LogSeguro.erro('Pasta temporária indisponível', erro);
      return null;
    }
  }

  /// Lista os arquivos conhecidos do app, do mais antigo para o mais novo.
  Future<List<ArquivoCache>> listar() async {
    final pasta = await _pasta();
    if (pasta == null || !await pasta.exists()) return const [];

    final arquivos = <ArquivoCache>[];
    await for (final entidade in pasta.list(followLinks: false)) {
      if (entidade is! File) continue;
      if (!_conhecido(p.basename(entidade.path))) continue;
      try {
        final estatistica = await entidade.stat();
        arquivos.add(
          ArquivoCache(
            caminho: entidade.path,
            bytes: estatistica.size,
            modificadoEm: estatistica.modified,
          ),
        );
      } catch (_) {
        // Arquivo apagado pelo sistema no meio da leitura: ignora.
      }
    }
    arquivos.sort((a, b) => a.modificadoEm.compareTo(b.modificadoEm));
    return arquivos;
  }

  /// Soma dos arquivos conhecidos e quantidade encontrada.
  Future<({int bytes, int quantidade})> medir() async {
    final arquivos = await listar();
    return (
      bytes: arquivos.fold<int>(0, (total, arquivo) => total + arquivo.bytes),
      quantidade: arquivos.length,
    );
  }

  /// Apaga os arquivos conhecidos com mais de [idade].
  ///
  /// Devolve quantos arquivos e quantos bytes saíram. Chamado na abertura do
  /// app e pelo botão "Limpar cache" do diagnóstico de armazenamento.
  Future<({int arquivos, int bytes})> limparAntigos({
    Duration idade = idadeParaLimpar,
    DateTime? agora,
  }) async {
    final limite = (agora ?? DateTime.now()).subtract(idade);
    final arquivos = await listar();
    var removidos = 0;
    var bytes = 0;
    for (final arquivo in arquivos) {
      if (!arquivo.modificadoEm.isBefore(limite)) continue;
      try {
        final file = File(arquivo.caminho);
        if (await file.exists()) await file.delete();
        removidos++;
        bytes += arquivo.bytes;
      } catch (erro) {
        LogSeguro.erro('Cache não apagado (${arquivo.nome})', erro);
      }
    }
    return (arquivos: removidos, bytes: bytes);
  }
}
