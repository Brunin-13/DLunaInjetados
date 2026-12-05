class Injetora {
  final String? id;
  final String nome;
  final String? fabricanteModelo;
  final String? observacoes;
  final DateTime criadoEm;
  final DateTime? atualizadoEm;
  final DateTime? deletadoEm;

  Injetora({
    this.id,
    required this.nome,
    this.fabricanteModelo,
    this.observacoes,
    DateTime? criadoEm,
    this.atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'fabricante_modelo': fabricanteModelo,
      'observacoes': observacoes,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm?.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory Injetora.fromMap(Map<String, dynamic> map) {
    return Injetora(
      id: map['id']?.toString(),
      nome: map['nome'] ?? '',
      fabricanteModelo: map['fabricante_modelo'],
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

  Injetora copyWith({
    String? id,
    String? nome,
    String? fabricanteModelo,
    String? observacoes,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
  }) {
    return Injetora(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      fabricanteModelo: fabricanteModelo ?? this.fabricanteModelo,
      observacoes: observacoes ?? this.observacoes,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
    );
  }
}
