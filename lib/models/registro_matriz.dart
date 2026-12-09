class RegistroMatriz {
  final String? id;

  /// A máquina é opcional: a peça pode ser classificada sem vincular a
  /// produção a uma injetora específica.
  final String? injetoraId;
  final String modeloId;
  final String calcadoId;
  final String classificacao;
  final double? bico;
  final String? descricao;
  final String nomeUsuario;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  RegistroMatriz({
    this.id,
    this.injetoraId,
    required this.modeloId,
    required this.calcadoId,
    required this.classificacao,
    this.bico,
    this.descricao,
    required this.nomeUsuario,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now(),
       atualizadoEm = atualizadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'injetora_id': injetoraId,
      'modelo_id': modeloId,
      'calcado_id': calcadoId,
      'classificacao': classificacao,
      'bico': bico,
      'descricao': descricao,
      'nome_usuario': nomeUsuario,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory RegistroMatriz.fromMap(Map<String, dynamic> map) {
    return RegistroMatriz(
      id: map['id']?.toString(),
      injetoraId: map['injetora_id']?.toString(),
      modeloId: map['modelo_id'] ?? '',
      calcadoId: map['calcado_id'] ?? '',
      classificacao: map['classificacao'] ?? '',
      bico: (map['bico'] as num?)?.toDouble(),
      descricao: map['descricao'],
      nomeUsuario: map['nome_usuario'] ?? '',
      criadoEm: DateTime.fromMillisecondsSinceEpoch(map['criado_em'] ?? 0),
      atualizadoEm: DateTime.fromMillisecondsSinceEpoch(
        map['atualizado_em'] ?? 0,
      ),
      deletadoEm: map['deletado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['deletado_em'])
          : null,
    );
  }
}
