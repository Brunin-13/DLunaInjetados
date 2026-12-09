class MaterialModelo {
  final String? id;
  final String modeloId;
  final String titulo;
  final String? numeracao;
  final double densidadeGcm3;
  final double volumeCm3;
  final double pesoGramas;
  final DateTime criadoEm;
  final DateTime? atualizadoEm;
  final DateTime? deletadoEm;

  MaterialModelo({
    this.id,
    required this.modeloId,
    required this.titulo,
    this.numeracao,
    required this.densidadeGcm3,
    required this.volumeCm3,
    required this.pesoGramas,
    DateTime? criadoEm,
    this.atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'modelo_id': modeloId,
      'titulo': titulo,
      'numeracao': numeracao,
      'densidade_g_cm3': densidadeGcm3,
      'volume_cm3': volumeCm3,
      'peso_gramas': pesoGramas,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm?.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory MaterialModelo.fromMap(Map<String, dynamic> map) {
    return MaterialModelo(
      id: map['id']?.toString(),
      modeloId: map['modelo_id']?.toString() ?? '',
      titulo: map['titulo']?.toString() ?? '',
      numeracao: map['numeracao']?.toString(),
      densidadeGcm3: (map['densidade_g_cm3'] as num?)?.toDouble() ?? 0,
      volumeCm3: (map['volume_cm3'] as num?)?.toDouble() ?? 0,
      pesoGramas: (map['peso_gramas'] as num?)?.toDouble() ?? 0,
      criadoEm: DateTime.fromMillisecondsSinceEpoch(
        (map['criado_em'] as num?)?.toInt() ?? 0,
      ),
      atualizadoEm: map['atualizado_em'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              (map['atualizado_em'] as num).toInt(),
            ),
      deletadoEm: map['deletado_em'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(
              (map['deletado_em'] as num).toInt(),
            ),
    );
  }
}
