class Matriz {
  final String? id;
  final String modeloId;
  final String nome;
  final double bicoMm;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  Matriz({
    this.id,
    required this.modeloId,
    required this.nome,
    required this.bicoMm,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now(),
       atualizadoEm = atualizadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'modelo_id': modeloId,
      'nome': nome,
      'bico_mm': bicoMm,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory Matriz.fromMap(Map<String, dynamic> map) {
    return Matriz(
      id: map['id']?.toString(),
      modeloId: map['modelo_id'] ?? '',
      nome: map['nome'] ?? '',
      bicoMm: (map['bico_mm'] as num?)?.toDouble() ?? 0,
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
