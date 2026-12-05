class RegistroHistorico {
  final String? id;
  final String
  tipo; // 'injetora', 'modelo', 'calcado', 'parametro', 'injetora_modelo'
  final String tabela;
  final String registroId;
  final String campo;
  final String? valorAntigo;
  final String? valorNovo;
  final String? contexto; // ex: "Injetora 03 · Modelo X · Calçado 38"
  final String nomeUsuario;
  final DateTime dataHora;

  RegistroHistorico({
    this.id,
    required this.tipo,
    required this.tabela,
    required this.registroId,
    required this.campo,
    this.valorAntigo,
    this.valorNovo,
    this.contexto,
    required this.nomeUsuario,
    DateTime? dataHora,
  }) : dataHora = dataHora ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tipo': tipo,
      'tabela': tabela,
      'registro_id': registroId,
      'campo': campo,
      'valor_antigo': valorAntigo,
      'valor_novo': valorNovo,
      'contexto': contexto,
      'nome_usuario': nomeUsuario,
      'data_hora': dataHora.millisecondsSinceEpoch,
    };
  }

  factory RegistroHistorico.fromMap(Map<String, dynamic> map) {
    return RegistroHistorico(
      id: map['id']?.toString(),
      tipo: map['tipo'] ?? '',
      tabela: map['tabela'] ?? '',
      registroId: map['registro_id'] ?? '',
      campo: map['campo'] ?? '',
      valorAntigo: map['valor_antigo'],
      valorNovo: map['valor_novo'],
      contexto: map['contexto'],
      nomeUsuario: map['nome_usuario'] ?? '',
      dataHora: DateTime.fromMillisecondsSinceEpoch(map['data_hora'] ?? 0),
    );
  }
}
