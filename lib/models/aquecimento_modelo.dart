class AquecimentoModelo {
  final String id;
  final String injetoraId;
  final String modeloId;
  final double aquecimento;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  AquecimentoModelo({
    required this.id,
    required this.injetoraId,
    required this.modeloId,
    required this.aquecimento,
    required this.criadoEm,
    required this.atualizadoEm,
    this.deletadoEm,
  });

  static String idPara(String injetoraId, String modeloId) =>
      '$injetoraId:$modeloId';

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'injetora_id': injetoraId,
      'modelo_id': modeloId,
      'aquecimento': aquecimento,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory AquecimentoModelo.fromMap(Map<String, dynamic> map) {
    final criadoEm = _data(map['criado_em']);
    final injetoraId = map['injetora_id']?.toString() ?? '';
    final modeloId = map['modelo_id']?.toString() ?? '';
    return AquecimentoModelo(
      id: map['id']?.toString() ?? idPara(injetoraId, modeloId),
      injetoraId: injetoraId,
      modeloId: modeloId,
      aquecimento: (map['aquecimento'] as num?)?.toDouble() ?? 0,
      criadoEm: criadoEm,
      atualizadoEm: _data(map['atualizado_em']),
      deletadoEm: map['deletado_em'] == null ? null : _data(map['deletado_em']),
    );
  }

  static DateTime _data(dynamic valor) =>
      DateTime.fromMillisecondsSinceEpoch((valor as num?)?.toInt() ?? 0);
}
