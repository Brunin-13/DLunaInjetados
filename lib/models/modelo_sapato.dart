class ModeloSapato {
  final String? id;
  final String nome;
  final String? paresPorHora;
  final String? codigo;
  final String? cor;
  final String? observacoes;
  final DateTime criadoEm;
  final DateTime? atualizadoEm;
  final DateTime? deletadoEm;

  ModeloSapato({
    this.id,
    required this.nome,
    this.paresPorHora,
    this.codigo,
    this.cor,
    this.observacoes,
    DateTime? criadoEm,
    this.atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'pares_por_hora': paresPorHora,
      'codigo': codigo,
      'cor': cor,
      'observacoes': observacoes,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm?.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory ModeloSapato.fromMap(Map<String, dynamic> map) {
    return ModeloSapato(
      id: map['id']?.toString(),
      nome: map['nome'] ?? '',
      paresPorHora: map['pares_por_hora']?.toString(),
      codigo: map['codigo'],
      cor: map['cor'],
      observacoes: map['observacoes'],
      criadoEm: DateTime.fromMillisecondsSinceEpoch(map['criado_em'] ?? 0),
      atualizadoEm: map['atualizado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['atualizado_em'])
          : null,
      deletadoEm: map['deletado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['deletado_em'])
          : null,
    );
  }

  ModeloSapato copyWith({
    String? id,
    String? nome,
    String? paresPorHora,
    String? codigo,
    String? cor,
    String? observacoes,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
  }) {
    return ModeloSapato(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      paresPorHora: paresPorHora ?? this.paresPorHora,
      codigo: codigo ?? this.codigo,
      cor: cor ?? this.cor,
      observacoes: observacoes ?? this.observacoes,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
    );
  }
}
