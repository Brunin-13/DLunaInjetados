import '../models/dosagem_importada.dart';
import '../utils/matriz_numeracao_sort.dart';

class ConfiguracaoLida {
  final String? nomeModelo;
  final List<DosagemImportada> dosagens;
  final String textoReconhecido;

  const ConfiguracaoLida({
    required this.nomeModelo,
    required this.dosagens,
    required this.textoReconhecido,
  });
}

ConfiguracaoLida analisarTextoConfiguracao(String texto) {
  final linhas = texto.split(RegExp(r'\r?\n'));
  final nomeModeloRegex =
      RegExp(r'^\s*(?:modelo|model)\s*[:\-]\s*(.+)$', caseSensitive: false);
  final linhaDosagemRegex = RegExp(
    r'^\s*(\d{1,3}\s*(?:r\s*1)?)\s*(?::|=|;|\||\s*-\s*|\s+)\s*'
    r'(\d{1,4}(?:[.,]\d+)?)\s*(?:g|gr|gramas?)?\s*$',
    caseSensitive: false,
  );
  String? nomeModelo;
  final dosagens = <DosagemImportada>[];

  for (final linha in linhas) {
    final nomeEncontrado = nomeModeloRegex.firstMatch(linha)?.group(1)?.trim();
    if (nomeEncontrado != null && nomeEncontrado.isNotEmpty) {
      nomeModelo ??= nomeEncontrado;
    }

    final correspondencia = linhaDosagemRegex.firstMatch(linha);
    if (correspondencia == null) continue;

    final numeracao = correspondencia
        .group(1)!
        .trim()
        .replaceAll(RegExp(r'\s*r\s*1$', caseSensitive: false), ' R1');
    final dosagem = correspondencia.group(2)!.replaceAll(',', '.');
    final valorDosagem = double.tryParse(dosagem);
    if (valorDosagem == null || !valorDosagem.isFinite || valorDosagem <= 0) {
      continue;
    }

    dosagens.add(
      DosagemImportada(
        numeracao: numeracao,
        dosagemGramas: valorDosagem,
      ),
    );
  }

  dosagens.sort(
    (a, b) => compararNumeracaoMatriz(a.numeracao, b.numeracao),
  );
  return ConfiguracaoLida(
    nomeModelo: nomeModelo,
    dosagens: List.unmodifiable(dosagens),
    textoReconhecido: texto,
  );
}
