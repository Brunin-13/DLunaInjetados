/// Um membro na lista de Usuários, já com o status efetivo calculado no
/// servidor (quem está invisível aparece como Offline para os outros).
class MembroPresenca {
  const MembroPresenca({
    required this.userId,
    required this.nome,
    required this.status,
    this.ultimoSinal,
    this.ultimoSync,
    this.alteracoesHoje = 0,
  });

  final String userId;
  final String nome;
  final String status;
  final DateTime? ultimoSinal;
  final DateTime? ultimoSync;
  final int alteracoesHoje;

  Map<String, dynamic> toCache() {
    return {
      'user_id': userId,
      'nome': nome,
      'status': status,
      'ultimo_sinal': ultimoSinal?.millisecondsSinceEpoch,
      'ultimo_sync': ultimoSync?.millisecondsSinceEpoch,
      'alteracoes_hoje': alteracoesHoje,
    };
  }

  factory MembroPresenca.fromMap(Map<String, dynamic> map) {
    return MembroPresenca(
      userId: map['user_id']?.toString() ?? '',
      nome: (map['nome'] as String?)?.trim().isNotEmpty == true
          ? map['nome'] as String
          : 'Sem nome',
      status: map['status']?.toString() ?? 'offline',
      ultimoSinal: _data(map['ultimo_sinal']),
      ultimoSync: _data(map['ultimo_sync']),
      alteracoesHoje: _inteiro(map['alteracoes_hoje']),
    );
  }

  static DateTime? _data(Object? valor) {
    if (valor == null) return null;
    if (valor is num) return DateTime.fromMillisecondsSinceEpoch(valor.toInt());
    return DateTime.tryParse('$valor')?.toLocal();
  }

  static int _inteiro(Object? valor) {
    if (valor is num) return valor.toInt();
    return int.tryParse('$valor') ?? 0;
  }
}

/// Resultado da lista de usuários, com indicação de dados salvos no aparelho.
class ListaPresenca {
  const ListaPresenca({
    required this.membros,
    this.atualizadoEm,
    this.offline = false,
    this.mensagem,
  });

  final List<MembroPresenca> membros;
  final DateTime? atualizadoEm;
  final bool offline;
  final String? mensagem;
}

/// Uma linha da atividade de um membro (sem valores antigos/novos).
class AtividadePresenca {
  const AtividadePresenca({
    required this.tipo,
    required this.tabela,
    required this.campo,
    this.contexto,
    required this.dataHora,
  });

  final String tipo;
  final String tabela;
  final String campo;
  final String? contexto;
  final DateTime dataHora;

  Map<String, dynamic> toCache() {
    return {
      'tipo': tipo,
      'tabela': tabela,
      'campo': campo,
      'contexto': contexto,
      'data_hora': dataHora.millisecondsSinceEpoch,
    };
  }

  factory AtividadePresenca.fromMap(Map<String, dynamic> map) {
    final data = map['data_hora'];
    return AtividadePresenca(
      tipo: map['tipo']?.toString() ?? '',
      tabela: map['tabela']?.toString() ?? '',
      campo: map['campo']?.toString() ?? '',
      contexto: map['contexto']?.toString(),
      dataHora: data is num
          ? DateTime.fromMillisecondsSinceEpoch(data.toInt())
          : DateTime.tryParse('$data')?.toLocal() ?? DateTime.now(),
    );
  }
}

/// Resultado da atividade, com a data do cache quando está offline.
class ListaAtividade {
  const ListaAtividade({
    required this.itens,
    this.offline = false,
    this.atualizadoEm,
    this.temMais = false,
  });

  final List<AtividadePresenca> itens;
  final bool offline;
  final DateTime? atualizadoEm;
  final bool temMais;
}
