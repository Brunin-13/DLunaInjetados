import '../models/configuracao_geral.dart';

/// Nome usado para guardar a identificação da ficha junto dos demais campos.
const String nomeCampoModeloConfiguracaoGeral = 'Modelo';

/// Quantidade de zonas que aparecem já na criação de uma ficha nova.
const int zonasIniciaisConfiguracaoGeral = 3;

/// Um parâmetro conhecido da ficha de configuração geral.
class ParametroPadraoConfiguracaoGeral {
  final String nome;

  /// Unidade exibida ao final do valor (ex.: graus nas temperaturas).
  final String? sufixo;

  final bool numerico;

  const ParametroPadraoConfiguracaoGeral({
    required this.nome,
    this.sufixo,
    this.numerico = true,
  });
}

/// Parâmetros que não são zonas e aparecem antes delas.
const List<ParametroPadraoConfiguracaoGeral> parametrosFixosConfiguracaoGeral =
    [
      ParametroPadraoConfiguracaoGeral(nome: 'Resfriamento'),
      ParametroPadraoConfiguracaoGeral(nome: 'Temperatura Bico', sufixo: '°'),
    ];

/// Modelo de um parâmetro de zona (Zona 1, Zona 2, Zona 3, ...).
ParametroPadraoConfiguracaoGeral parametroZonaConfiguracaoGeral(int numero) =>
    ParametroPadraoConfiguracaoGeral(nome: 'Zona $numero', sufixo: '°');

/// Ficha inicial: resfriamento, temperatura do bico e as primeiras zonas.
List<ParametroPadraoConfiguracaoGeral> get parametrosPadraoConfiguracaoGeral =>
    [
      ...parametrosFixosConfiguracaoGeral,
      for (var numero = 1; numero <= zonasIniciaisConfiguracaoGeral; numero++)
        parametroZonaConfiguracaoGeral(numero),
    ];

const String _acentuadas = 'áàâãäéèêëíìîïóòôõöúùûüç';
const String _semAcento = 'aaaaaeeeeiiiiooooouuuuc';

/// Minúsculas, sem acentos e sem pontuação, para comparar nomes de campos.
String normalizarNomeParametro(String nome) {
  final minusculo = nome.trim().toLowerCase();
  final buffer = StringBuffer();
  for (final rune in minusculo.runes) {
    final caractere = String.fromCharCode(rune);
    final indice = _acentuadas.indexOf(caractere);
    buffer.write(indice >= 0 ? _semAcento[indice] : caractere);
  }
  return buffer.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Indica se o campo guarda a identificação (modelo) da ficha.
bool ehCampoModeloConfiguracaoGeral(String nome) {
  final normalizado = normalizarNomeParametro(nome);
  return normalizado == 'modelo' ||
      normalizado == 'model' ||
      normalizado.startsWith('modelo ');
}

/// Número da zona quando o nome é "Zona N" (aceita "zona 10", "ZONA2"...).
int? numeroZonaConfiguracaoGeral(String nome) {
  final normalizado = normalizarNomeParametro(nome);
  final match = RegExp(r'\bzona\s*(\d+)\b').firstMatch(normalizado);
  if (match == null) return null;
  final numero = int.tryParse(match.group(1)!);
  if (numero == null || numero <= 0) return null;
  return numero;
}

/// Descobre qual parâmetro conhecido corresponde ao nome informado.
ParametroPadraoConfiguracaoGeral? parametroPadraoDoNome(String nome) {
  final normalizado = normalizarNomeParametro(nome);
  if (normalizado.isEmpty) return null;

  if (normalizado.contains('resfriamento') ||
      normalizado.contains('refrigeracao') ||
      normalizado.contains('arrefecimento')) {
    return parametrosFixosConfiguracaoGeral[0];
  }
  if (normalizado.contains('temperatura') && normalizado.contains('bico')) {
    return parametrosFixosConfiguracaoGeral[1];
  }

  final numeroZona = numeroZonaConfiguracaoGeral(nome);
  if (numeroZona != null) return parametroZonaConfiguracaoGeral(numeroZona);
  return null;
}

/// Nome padronizado do parâmetro ("Zona 4", "Temperatura Bico"...).
String? casarParametroPadrao(String nome) => parametroPadraoDoNome(nome)?.nome;

/// Sufixo de unidade do parâmetro, quando existir.
String? sufixoParametroPorNome(String nome) =>
    parametroPadraoDoNome(nome)?.sufixo;

/// Identificação (modelo) da ficha, se estiver preenchida.
String? identificacaoConfiguracaoGeral(
  Iterable<CampoConfiguracaoGeral> campos,
) {
  for (final campo in campos) {
    if (ehCampoModeloConfiguracaoGeral(campo.nome) &&
        campo.texto.trim().isNotEmpty) {
      return campo.texto.trim();
    }
  }
  return null;
}

/// Remove o sufixo de unidade do valor para exibir apenas o número no campo.
String limparValorComSufixo(String texto, String? sufixo) {
  final valor = texto.trim();
  if (sufixo == null || sufixo.isEmpty) return valor;
  final regex = RegExp(
    '\\s*${RegExp.escape(sufixo)}\\s*c?\\s*\$',
    caseSensitive: false,
  );
  return valor.replaceFirst(regex, '').trim();
}

/// Acrescenta o sufixo de unidade ao valor salvo (ex.: 55 -> 55°).
String formatarValorParametro(String texto, String? sufixo) {
  final valor = texto.trim();
  if (valor.isEmpty) return valor;
  if (sufixo == null || sufixo.isEmpty) return valor;
  if (valor.endsWith(sufixo)) return valor;
  return '$valor$sufixo';
}

/// Coloca o modelo primeiro, depois os parâmetros conhecidos e por fim os extras.
List<CampoConfiguracaoGeral> ordenarCamposConfiguracaoGeral(
  Iterable<CampoConfiguracaoGeral> campos,
) {
  final lista = campos.toList();
  bool ehModelo(CampoConfiguracaoGeral campo) =>
      ehCampoModeloConfiguracaoGeral(campo.nome);
  final ordenados = <CampoConfiguracaoGeral>[...lista.where(ehModelo)];

  for (final parametro in parametrosFixosConfiguracaoGeral) {
    ordenados.addAll(
      lista.where(
        (campo) =>
            !ehModelo(campo) &&
            parametroPadraoDoNome(campo.nome)?.nome == parametro.nome,
      ),
    );
  }

  final zonas =
      lista
          .where(
            (campo) =>
                !ehModelo(campo) &&
                numeroZonaConfiguracaoGeral(campo.nome) != null,
          )
          .toList()
        ..sort(
          (a, b) => numeroZonaConfiguracaoGeral(
            a.nome,
          )!.compareTo(numeroZonaConfiguracaoGeral(b.nome)!),
        );
  ordenados.addAll(zonas);

  ordenados.addAll(
    lista.where(
      (campo) => !ehModelo(campo) && parametroPadraoDoNome(campo.nome) == null,
    ),
  );
  return ordenados;
}

/// Texto da ficha no formato "Modelo: X" / "Resfriamento: 8" / ...
String textoConfiguracaoGeral(Iterable<CampoConfiguracaoGeral> campos) {
  return ordenarCamposConfiguracaoGeral(
    campos,
  ).map((campo) => '${campo.nome}: ${campo.texto}').join('\n');
}

/// Valor pronto para exibir, já com a unidade do parâmetro padrão.
String valorExibicaoConfiguracaoGeral(CampoConfiguracaoGeral campo) {
  final parametro = parametroPadraoDoNome(campo.nome);
  if (parametro == null) return campo.texto;
  return formatarValorParametro(campo.texto, parametro.sufixo);
}

/// Mesmo formato de [textoConfiguracaoGeral], mas com as unidades visíveis.
String textoExibicaoConfiguracaoGeral(Iterable<CampoConfiguracaoGeral> campos) {
  return ordenarCamposConfiguracaoGeral(campos)
      .map((campo) => '${campo.nome}: ${valorExibicaoConfiguracaoGeral(campo)}')
      .join('\n');
}
