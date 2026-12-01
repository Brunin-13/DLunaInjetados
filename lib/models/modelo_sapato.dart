class ModeloSapato {
  final String? id;
  final String nome;
  final String? codigo;
  final String? cor;
  final String? observacoes;
  final DateTime criadoEm;
  final DateTime? atualizadoEm;

  ModeloSapato({
    this.id,
    required this.nome,
    this.codigo,
    this.cor,
    this.observacoes,
    DateTime? criadoEm,
    this.atualizadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'codigo': codigo,
      'cor': cor,
      'observacoes': observacoes,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm?.millisecondsSinceEpoch,
    };
  }

  factory ModeloSapato.fromMap(Map<String, dynamic> map) {
    return ModeloSapato(
      id: map['id']?.toString(),
      nome: map['nome'] ?? '',
      codigo: map['codigo'],
      cor: map['cor'],
      observacoes: map['observacoes'],
      criadoEm: DateTime.fromMillisecondsSinceEpoch(map['criado_em'] ?? 0),
      atualizadoEm: map['atualizado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['atualizado_em'])
          : null,
    );
  }

  ModeloSapato copyWith({
    String? id,
    String? nome,
    String? codigo,
    String? cor,
    String? observacoes,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
  }) {
    return ModeloSapato(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      codigo: codigo ?? this.codigo,
      cor: cor ?? this.cor,
      observacoes: observacoes ?? this.observacoes,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
    );
  }
}
