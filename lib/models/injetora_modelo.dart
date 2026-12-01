class InjetoraModelo {
  final String? injetoraId;
  final String? modeloId;
  final DateTime? criadoEm;

  InjetoraModelo({
    this.injetoraId,
    this.modeloId,
    this.criadoEm,
  });

  Map<String, dynamic> toMap() {
    return {
      'injetora_id': injetoraId,
      'modelo_id': modeloId,
      'criado_em': criadoEm?.millisecondsSinceEpoch,
    };
  }

  factory InjetoraModelo.fromMap(Map<String, dynamic> map) {
    return InjetoraModelo(
      injetoraId: map['injetora_id']?.toString(),
      modeloId: map['modelo_id']?.toString(),
      criadoEm: map['criado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(map['criado_em'])
          : null,
    );
  }
}
