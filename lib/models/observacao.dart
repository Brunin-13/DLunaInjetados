import 'dart:convert';

class ComentarioObservacao {
  final String id;
  final String texto;
  final String nomeUsuario;

  /// Id da conta que escreveu o comentário. Vazio em comentários antigos, que
  /// foram gravados antes de o servidor carimbar o autor.
  final String usuarioId;
  final DateTime criadoEm;

  const ComentarioObservacao({
    required this.id,
    required this.texto,
    required this.nomeUsuario,
    this.usuarioId = '',
    required this.criadoEm,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'texto': texto,
      'nome_usuario': nomeUsuario,
      'usuario_id': usuarioId,
      'criado_em': criadoEm.millisecondsSinceEpoch,
    };
  }

  factory ComentarioObservacao.fromMap(Map<String, dynamic> map) {
    return ComentarioObservacao(
      id: map['id']?.toString() ?? '',
      texto: map['texto']?.toString() ?? '',
      nomeUsuario: map['nome_usuario']?.toString() ?? '',
      usuarioId: map['usuario_id']?.toString() ?? '',
      criadoEm: DateTime.fromMillisecondsSinceEpoch(
        (map['criado_em'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

class Observacao {
  final String? id;
  final String texto;
  final String tag;
  final String nomeUsuario;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;
  final bool fixado;
  final bool concluido;
  final String? cor;
  final int votosPositivos;
  final int votosNegativos;

  /// Voto de cada usuário nesta anotação: 1 = 👍, -1 = 👎.
  ///
  /// Guardar o voto por usuário evita que a mesma pessoa vote várias vezes e
  /// permite alternar entre curtir e não curtir. Vai para a nuvem junto com a
  /// anotação para acompanhar o usuário em outros aparelhos.
  final Map<String, int> votosUsuarios;
  final List<ComentarioObservacao> comentarios;

  Observacao({
    this.id,
    required this.texto,
    required this.tag,
    required this.nomeUsuario,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    this.deletadoEm,
    this.fixado = false,
    this.concluido = false,
    this.cor,
    this.votosPositivos = 0,
    this.votosNegativos = 0,
    this.votosUsuarios = const {},
    this.comentarios = const [],
  }) : criadoEm = criadoEm ?? DateTime.now(),
       atualizadoEm = atualizadoEm ?? DateTime.now();

  /// Tags disponíveis no mural. O usuário escolhe uma delas ao escrever.
  static const List<String> tags = [
    'Geral',
    'Produção',
    'Qualidade',
    'Manutenção',
    'Segurança',
    'Ideia',
    'Urgente',
  ];

  /// Cores personalizadas disponíveis para recados.
  static const List<String> coresDisponiveis = [
    'padrao',
    'vermelho',
    'azul',
    'verde',
    'amarelo',
    'roxo',
    'laranja',
    'teal',
  ];

  static String encodeComentarios(List<ComentarioObservacao> comentarios) {
    return jsonEncode(comentarios.map((c) => c.toMap()).toList());
  }

  static String encodeVotosUsuarios(Map<String, int> votos) {
    return jsonEncode(votos);
  }

  static Map<String, int> decodeVotosUsuarios(dynamic raw) {
    if (raw == null) return const {};
    dynamic decoded = raw;
    if (raw is String) {
      final texto = raw.trim();
      if (texto.isEmpty) return const {};
      try {
        decoded = jsonDecode(texto);
      } catch (_) {
        return const {};
      }
    }
    if (decoded is! Map) return const {};
    final votos = <String, int>{};
    decoded.forEach((usuario, voto) {
      if (usuario is! String) return;
      final valor = voto is num ? voto.toInt() : int.tryParse('$voto');
      if (valor != null && (valor == 1 || valor == -1)) {
        votos[usuario] = valor;
      }
    });
    return votos;
  }

  static List<ComentarioObservacao> decodeComentarios(dynamic raw) {
    if (raw == null) return const [];
    String texto;
    if (raw is String) {
      texto = raw.trim();
    } else {
      texto = raw.toString().trim();
    }
    if (texto.isEmpty || texto == '[]') return const [];
    try {
      final decoded = jsonDecode(texto);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (e) => ComentarioObservacao.fromMap(Map<String, dynamic>.from(e)),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'texto': texto,
      'tag': tag,
      'nome_usuario': nomeUsuario,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
      'fixado': fixado ? 1 : 0,
      'concluido': concluido ? 1 : 0,
      'cor': cor,
      'votos_positivos': votosPositivos,
      'votos_negativos': votosNegativos,
      'votos_usuarios': encodeVotosUsuarios(votosUsuarios),
      'comentarios': encodeComentarios(comentarios),
    };
  }

  factory Observacao.fromMap(Map<String, dynamic> map) {
    return Observacao(
      id: map['id']?.toString(),
      texto: map['texto']?.toString() ?? '',
      tag: map['tag']?.toString() ?? 'Geral',
      nomeUsuario: map['nome_usuario']?.toString() ?? '',
      criadoEm: DateTime.fromMillisecondsSinceEpoch(
        (map['criado_em'] as num?)?.toInt() ?? 0,
      ),
      atualizadoEm: DateTime.fromMillisecondsSinceEpoch(
        (map['atualizado_em'] as num?)?.toInt() ?? 0,
      ),
      deletadoEm: map['deletado_em'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              (map['deletado_em'] as num).toInt(),
            )
          : null,
      fixado: (map['fixado'] as num?)?.toInt() == 1,
      concluido: (map['concluido'] as num?)?.toInt() == 1,
      cor: map['cor']?.toString(),
      votosPositivos: (map['votos_positivos'] as num?)?.toInt() ?? 0,
      votosNegativos: (map['votos_negativos'] as num?)?.toInt() ?? 0,
      votosUsuarios: decodeVotosUsuarios(map['votos_usuarios']),
      comentarios: decodeComentarios(map['comentarios']),
    );
  }

  Observacao copyWith({
    String? id,
    String? texto,
    String? tag,
    String? nomeUsuario,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
    bool? fixado,
    bool? concluido,
    String? cor,
    bool limparCor = false,
    int? votosPositivos,
    int? votosNegativos,
    Map<String, int>? votosUsuarios,
    List<ComentarioObservacao>? comentarios,
  }) {
    return Observacao(
      id: id ?? this.id,
      texto: texto ?? this.texto,
      tag: tag ?? this.tag,
      nomeUsuario: nomeUsuario ?? this.nomeUsuario,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
      fixado: fixado ?? this.fixado,
      concluido: concluido ?? this.concluido,
      cor: limparCor ? null : (cor ?? this.cor),
      votosPositivos: votosPositivos ?? this.votosPositivos,
      votosNegativos: votosNegativos ?? this.votosNegativos,
      votosUsuarios: votosUsuarios ?? this.votosUsuarios,
      comentarios: comentarios ?? this.comentarios,
    );
  }
}
