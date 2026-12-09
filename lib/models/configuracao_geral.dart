import 'dart:convert';

class CampoConfiguracaoGeral {
  final String nome;
  final String texto;

  const CampoConfiguracaoGeral({required this.nome, required this.texto});

  Map<String, dynamic> toMap() => {'nome': nome, 'texto': texto};

  factory CampoConfiguracaoGeral.fromMap(Map<String, dynamic> map) =>
      CampoConfiguracaoGeral(
        nome: map['nome'] as String? ?? '',
        texto: map['texto'] as String? ?? '',
      );
}

class ConfiguracaoGeral {
  /// Identificador usado pela ficha antiga, de quando existia só uma.
  static const String idUnico = 'geral';

  final String id;
  final List<CampoConfiguracaoGeral> campos;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  const ConfiguracaoGeral({
    required this.id,
    required this.campos,
    required this.criadoEm,
    required this.atualizadoEm,
    this.deletadoEm,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'itens_json': jsonEncode(campos.map((campo) => campo.toMap()).toList()),
    'criado_em': criadoEm.millisecondsSinceEpoch,
    'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
    'deletado_em': deletadoEm?.millisecondsSinceEpoch,
  };

  factory ConfiguracaoGeral.fromMap(Map<String, dynamic> map) {
    final itensDecodificados = _decodificarItens(map['itens_json']);
    int timestamp(String campo) => (map[campo] as num?)?.toInt() ?? 0;

    return ConfiguracaoGeral(
      id: map['id']?.toString() ?? idUnico,
      campos: [
        for (final item in itensDecodificados)
          if (item is Map)
            CampoConfiguracaoGeral.fromMap(Map<String, dynamic>.from(item)),
      ],
      criadoEm: DateTime.fromMillisecondsSinceEpoch(timestamp('criado_em')),
      atualizadoEm: DateTime.fromMillisecondsSinceEpoch(
        timestamp('atualizado_em'),
      ),
      deletadoEm: map['deletado_em'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(timestamp('deletado_em')),
    );
  }

  /// A ficha é guardada como JSON na coluna `itens_json`. Um registro antigo,
  /// vazio ou corrompido não pode derrubar a sincronização inteira: nesse caso
  /// a lista de campos volta vazia e o usuário reabre a ficha para preencher.
  static List<dynamic> _decodificarItens(dynamic bruto) {
    if (bruto is! String || bruto.trim().isEmpty) return const [];
    try {
      final decodificado = jsonDecode(bruto);
      return decodificado is List ? decodificado : const [];
    } on FormatException {
      return const [];
    }
  }
}
