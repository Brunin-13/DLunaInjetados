import '../models/dosagem_importada.dart';
import '../utils/matriz_numeracao_sort.dart';

class ConfiguracaoLida {
  final String? nomeModelo;
  final List<DosagemImportada> dosagens;
  final double? fluxo;
  final double? pressao;
  final String textoReconhecido;

  const ConfiguracaoLida({
    required this.nomeModelo,
    required this.dosagens,
    required this.fluxo,
    required this.pressao,
    required this.textoReconhecido,
  });

  bool get temConfiguracaoDeMaquina => fluxo != null || pressao != null;
}

final _nomeModeloRegex = RegExp(
  r'^\s*[\-•*]?\s*(?:modelo|model)\b\s*[:\-–.]?\s*(.+)$',
  caseSensitive: false,
);

// Linhas de parâmetros da máquina não são numeração/dosagem.
final _parametroRegex = RegExp(
  r'^\s*(?:zona|fluxo|vaz[aã]o|press[aã]o|temperatura|temp\.?|'
  r'resfriamento|aquecimento|dica|dosagem|peso|ciclo|inje[cç][aã]o|'
  r'bico|material|cor|data|cliente|qtd|quantidade|modelo|model|'
  r'total|m[eé]dia|observa[cç][aã]o)\b',
  caseSensitive: false,
);

// Procura "numeração" seguida de "dosagem" em qualquer posição da linha.
// Aceita separadores como : = - – | ; > » ~ → e espaço, e o sufixo g/gr.
final _dosagemRegex = RegExp(
  r'(?:^|\D)'
  r'(\d{1,3}(?:\s*[rR]\s*[1ilIL])?)'
  r'\s*(?:[:=\-–—~>»|;→]+\s*|\s+)'
  r'(\d{1,4}(?:[.,]\d{1,2})?)'
  r'\s*(?:g|gr|gramas?)?',
  caseSensitive: false,
);

// Numerações escritas em faixa, como "33/34 140" ou "33/34: 140 g": a mesma
// dosagem vale para as duas.
final _faixaNumeracaoRegex = RegExp(
  r'(\d{2,3})\s*[/]\s*(\d{2,3})\s*[:=\-–—]?\s*'
  r'(\d{1,4}(?:[.,]\d{1,2})?)',
  caseSensitive: false,
);

final _numeracaoR1Regex = RegExp(r'\s*[rR]\s*[1ilIL]$');
final _somenteNumeracaoRegex = RegExp(
  r'^\s*(\d{2,3}(?:\s*[rR]\s*[1ilIL])?)\s*$',
  caseSensitive: false,
);
final _somenteDosagemRegex = RegExp(
  r'^\s*(\d{1,4}(?:[.,]\d{1,2})?)\s*(?:g|gr|gramas?)?\s*$',
  caseSensitive: false,
);
final _codigoModeloRegex = RegExp(r'^\s*(\d{3,6})\s*$');

// Fluxo/vazão e pressão costumam vir rotulados na mesma ficha.
final _fluxoRegex = RegExp(
  r'\b(?:fluxo|vaz[aã]o)\b\s*[:=\-–]?\s*(\d{1,4}(?:[.,]\d+)?)',
  caseSensitive: false,
);
final _pressaoRegex = RegExp(
  r'\bpress[aã]o\b(?:\s+de\s+inje[cç][aã]o)?\s*[:=\-–]?\s*'
  r'(\d{1,4}(?:[.,]\d+)?)',
  caseSensitive: false,
);

double? _valorPositivo(RegExp regex, String linha) {
  final correspondencia = regex.firstMatch(linha);
  if (correspondencia == null) return null;
  final valor = double.tryParse(correspondencia.group(1)!.replaceAll(',', '.'));
  if (valor == null || !valor.isFinite || valor <= 0) return null;
  return valor;
}

/// Corrige confusões comuns do OCR em trechos que misturam letras e números,
/// como "1O5" -> "105" e "I40" -> "140".
///
/// Só troca quando o resultado vira um número de dosagem plausível (até 5000).
/// Códigos e nomes de modelo como "SB12" (que viraria "5812") ficam intactos.
String _normalizarNumeros(String linha) {
  return linha.replaceAllMapped(RegExp(r'[0-9OoIl|SB]{2,}'), (correspondencia) {
    final trecho = correspondencia.group(0)!;
    if (!RegExp(r'\d').hasMatch(trecho)) return trecho;
    final normalizado = trecho
        .replaceAll('O', '0')
        .replaceAll('o', '0')
        .replaceAll('I', '1')
        .replaceAll('l', '1')
        .replaceAll('|', '1')
        .replaceAll('S', '5')
        .replaceAll('B', '8');
    if (!RegExp(r'^\d+$').hasMatch(normalizado)) return trecho;
    final valor = int.tryParse(normalizado);
    if (valor == null || valor > 5000) return trecho;
    return normalizado;
  });
}

double? _numeroDaNumeracao(String numeracao) {
  final match = RegExp(r'\d+').firstMatch(numeracao);
  if (match == null) return null;
  return double.tryParse(match.group(0)!);
}

bool _numeracaoPlausivel(String numeracao) {
  final numero = _numeroDaNumeracao(numeracao);
  return numero != null && numero >= 10 && numero <= 70;
}

ConfiguracaoLida analisarTextoConfiguracao(String texto) {
  final linhas = texto.split(RegExp(r'\r?\n'));
  String? nomeModelo;
  double? fluxo;
  double? pressao;
  final dosagens = <DosagemImportada>[];

  for (final linhaOriginal in linhas) {
    final linha = _normalizarNumeros(linhaOriginal);

    final nomeEncontrado = _nomeModeloRegex
        .firstMatch(linhaOriginal)
        ?.group(1)
        ?.trim();
    if (nomeEncontrado != null && nomeEncontrado.isNotEmpty) {
      nomeModelo ??= nomeEncontrado;
    }

    fluxo ??= _valorPositivo(_fluxoRegex, linha);
    pressao ??= _valorPositivo(_pressaoRegex, linha);

    if (_parametroRegex.hasMatch(linha)) continue;

    var achouFaixa = false;
    for (final faixa in _faixaNumeracaoRegex.allMatches(linha)) {
      final primeira = faixa.group(1)!;
      final segunda = faixa.group(2)!;
      final dosagem = faixa.group(3)!.replaceAll(',', '.');
      final valor = double.tryParse(dosagem);
      if (valor == null || valor < 30 || valor > 5000) continue;
      if (!_numeracaoPlausivel(primeira) || !_numeracaoPlausivel(segunda)) {
        continue;
      }
      dosagens.add(DosagemImportada(numeracao: primeira, dosagemGramas: valor));
      dosagens.add(DosagemImportada(numeracao: segunda, dosagemGramas: valor));
      achouFaixa = true;
    }
    if (achouFaixa) continue;

    for (final correspondencia in _dosagemRegex.allMatches(linha)) {
      final numeracao = correspondencia
          .group(1)!
          .replaceAll(_numeracaoR1Regex, ' R1')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ');
      final dosagem = correspondencia.group(2)!.replaceAll(',', '.');
      final valorDosagem = double.tryParse(dosagem);
      // Dosagens de sapato ficam bem acima de 5 g; o limite evita que um
      // número qualquer reconhecido pela metade vire dosagem.
      if (valorDosagem == null ||
          !valorDosagem.isFinite ||
          valorDosagem < 30 ||
          valorDosagem > 5000) {
        continue;
      }
      if (!_numeracaoPlausivel(numeracao)) continue;

      dosagens.add(
        DosagemImportada(numeracao: numeracao, dosagemGramas: valorDosagem),
      );
    }
  }

  // Se o OCR separou as colunas em linhas, junta numeração e dosagem na ordem.
  if (dosagens.isEmpty) {
    dosagens.addAll(_parearColunas(linhas));
  }

  // O mesmo par pode aparecer em mais de uma regra (faixa + linha); mantém um
  // só de cada.
  final vistos = <String>{};
  dosagens.removeWhere(
    (dosagem) => !vistos.add('${dosagem.numeracao}|${dosagem.dosagemGramas}'),
  );

  nomeModelo ??= _tituloProvavel(linhas);

  dosagens.sort((a, b) => compararNumeracaoMatriz(a.numeracao, b.numeracao));
  return ConfiguracaoLida(
    nomeModelo: nomeModelo,
    dosagens: List.unmodifiable(dosagens),
    fluxo: fluxo,
    pressao: pressao,
    textoReconhecido: texto,
  );
}

/// Alguns OCRs devolvem a tabela como uma coluna de numerações seguida de uma
/// coluna de dosagens. Este fallback só roda quando nada foi encontrado antes.
List<DosagemImportada> _parearColunas(List<String> linhas) {
  final numeracoes = <String>[];
  final dosagens = <double>[];

  for (final linhaOriginal in linhas) {
    final linha = _normalizarNumeros(linhaOriginal);
    final numeracao = _somenteNumeracaoRegex
        .firstMatch(linha)
        ?.group(1)
        ?.trim();
    if (numeracao != null && _numeracaoPlausivel(numeracao)) {
      numeracoes.add(numeracao.replaceAll(_numeracaoR1Regex, ' R1').trim());
      continue;
    }
    final dosagem = _somenteDosagemRegex.firstMatch(linha)?.group(1);
    if (dosagem != null) {
      final valor = double.tryParse(dosagem.replaceAll(',', '.'));
      // Dosagens de sapato ficam acima de 50 g; isso evita confundir com
      // numerações soltas que sobraram da outra coluna.
      if (valor != null && valor.isFinite && valor >= 30 && valor <= 5000) {
        dosagens.add(valor);
      }
    }
  }

  if (numeracoes.isEmpty || dosagens.isEmpty) return const [];

  // Uma célula mal lida não pode zerar a importação inteira: pareia o que dá
  // e deixa o restante para o usuário conferir na tela.
  final total = numeracoes.length < dosagens.length
      ? numeracoes.length
      : dosagens.length;
  if (total < 2) return const [];

  return [
    for (var i = 0; i < total; i++)
      DosagemImportada(numeracao: numeracoes[i], dosagemGramas: dosagens[i]),
  ];
}

/// Quando a foto não tem o rótulo "Modelo:", usa o código ou o primeiro título.
String? _tituloProvavel(List<String> linhas) {
  const ignorados = {
    'aquecimento',
    'bico',
    'ciclo',
    'cliente',
    'cor',
    'data',
    'dica',
    'dosagem',
    'dosagens',
    'fluxo',
    'injeção',
    'injecao',
    'material',
    'model',
    'modelo',
    'numeracao',
    'numeração',
    'numeracoes',
    'numerações',
    'observacao',
    'observação',
    'peso',
    'pesos',
    'pressao',
    'pressão',
    'quantidade',
    'qtd',
    'resfriamento',
    'tamanho',
    'tamanhos',
    'temperatura',
    'total',
    'vazao',
    'vazão',
    'zona',
  };

  // Prefixos que indicam parâmetro da máquina, mesmo com pequenos erros do
  // OCR (ex.: "Aqecimenta" em vez de "Aquecimento").
  const prefixosIgnorados = [
    'aqe',
    'bic',
    'client',
    'contra',
    'dica',
    'dosag',
    'flux',
    'inje',
    'material',
    'model',
    'numer',
    'peso',
    'press',
    'quant',
    'resfri',
    'taman',
    'temperat',
    'total',
    'vaz',
    'zon',
  ];

  bool ehLinhaIgnorada(String texto) {
    if (_dosagemRegex.hasMatch(texto)) return true;
    if (_fluxoRegex.hasMatch(texto) || _pressaoRegex.hasMatch(texto)) {
      return true;
    }
    if (_parametroRegex.hasMatch(texto)) return true;
    final minusculo = texto.toLowerCase();
    for (final prefixo in prefixosIgnorados) {
      if (minusculo.startsWith(prefixo)) return true;
    }
    final primeiraPalavra = RegExp(
      r'^[A-Za-zÀ-ÿ]+',
    ).firstMatch(texto)?.group(0)?.toLowerCase();
    return primeiraPalavra != null && ignorados.contains(primeiraPalavra);
  }

  // Primeiro tenta um código de modelo isolado de 4 a 6 dígitos (ex.: 3120).
  // Só olha o topo da ficha: um número isolado no meio da tabela costuma ser
  // numeração/dosagem, não o modelo.
  var examinadas = 0;
  for (final linha in linhas) {
    final texto = linha.trim();
    if (texto.isEmpty) continue;
    examinadas++;
    if (examinadas > 4) break;
    final codigo = _codigoModeloRegex.firstMatch(_normalizarNumeros(texto));
    if (codigo != null && codigo.group(1)!.length >= 4) {
      return codigo.group(1);
    }
  }

  for (final linha in linhas) {
    final texto = linha.trim();
    if (texto.length < 2) continue;
    if (ehLinhaIgnorada(texto)) continue;
    if (!RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(texto)) continue;
    if (!_nomePareceValido(texto)) continue;

    // "3120 Maq 6": o código do modelo é o número do começo da linha.
    final codigoInicial = RegExp(
      r'^\s*(\d{4,6})\b',
    ).firstMatch(_normalizarNumeros(texto));
    if (codigoInicial != null) return codigoInicial.group(1);

    return texto;
  }

  return null;
}

/// Rejeita textos que parecem lixo do OCR (letras maiúsculas no meio de uma
/// palavra, falta de vogais) para não preencher o nome do modelo errado.
bool _nomePareceValido(String texto) {
  final limpo = texto.trim();
  if (limpo.length < 2 || limpo.length > 40) return false;
  if (RegExp(r'[a-z][A-Z]').hasMatch(limpo)) return false;

  final letras = RegExp(r'[A-Za-zÀ-ÿ]').allMatches(limpo).length;
  final digitos = RegExp(r'\d').allMatches(limpo).length;
  if (digitos >= 3 && letras <= 2) return false;
  if (letras >= 6) {
    final vogais = RegExp(
      r'[aeiouAEIOUáàâãäéèêëíìîïóòôõöúùûü]',
    ).allMatches(limpo).length;
    if (vogais / letras < 0.2) return false;
  }
  return true;
}
