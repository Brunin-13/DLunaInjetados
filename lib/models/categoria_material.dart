class CategoriaMaterial {
  final String? id;
  final String nome;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  CategoriaMaterial({
    this.id,
    required this.nome,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now(),
       atualizadoEm = atualizadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory CategoriaMaterial.fromMap(Map<String, dynamic> map) {
    return CategoriaMaterial(
      id: map['id']?.toString(),
      nome: map['nome']?.toString() ?? '',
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
    );
  }

  CategoriaMaterial copyWith({
    String? id,
    String? nome,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
  }) {
    return CategoriaMaterial(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
    );
  }
}

/// Subcategoria de uma categoria de material. Representa uma matéria e/ou
/// o percentual dela na composição (ex.: "Pigmento · 2,5%").
class SubcategoriaMaterial {
  final String? id;
  final String categoriaId;
  final String nome;
  final double? percentual;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  SubcategoriaMaterial({
    this.id,
    required this.categoriaId,
    required this.nome,
    this.percentual,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now(),
       atualizadoEm = atualizadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'categoria_id': categoriaId,
      'nome': nome,
      'percentual': percentual,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory SubcategoriaMaterial.fromMap(Map<String, dynamic> map) {
    return SubcategoriaMaterial(
      id: map['id']?.toString(),
      categoriaId: map['categoria_id']?.toString() ?? '',
      nome: map['nome']?.toString() ?? '',
      percentual: (map['percentual'] as num?)?.toDouble(),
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
    );
  }

  SubcategoriaMaterial copyWith({
    String? id,
    String? categoriaId,
    String? nome,
    double? percentual,
    bool limparPercentual = false,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
  }) {
    return SubcategoriaMaterial(
      id: id ?? this.id,
      categoriaId: categoriaId ?? this.categoriaId,
      nome: nome ?? this.nome,
      percentual: limparPercentual ? null : (percentual ?? this.percentual),
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
    );
  }
}

/// Matéria-prima disponível na empresa (catálogo separado das composições).
class MateriaDisponivel {
  final String? id;
  final String nome;
  final String? observacao;
  final DateTime criadoEm;
  final DateTime atualizadoEm;
  final DateTime? deletadoEm;

  MateriaDisponivel({
    this.id,
    required this.nome,
    this.observacao,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    this.deletadoEm,
  }) : criadoEm = criadoEm ?? DateTime.now(),
       atualizadoEm = atualizadoEm ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nome': nome,
      'observacao': observacao,
      'criado_em': criadoEm.millisecondsSinceEpoch,
      'atualizado_em': atualizadoEm.millisecondsSinceEpoch,
      'deletado_em': deletadoEm?.millisecondsSinceEpoch,
    };
  }

  factory MateriaDisponivel.fromMap(Map<String, dynamic> map) {
    return MateriaDisponivel(
      id: map['id']?.toString(),
      nome: map['nome']?.toString() ?? '',
      observacao: map['observacao']?.toString(),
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
    );
  }

  MateriaDisponivel copyWith({
    String? id,
    String? nome,
    String? observacao,
    bool limparObservacao = false,
    DateTime? criadoEm,
    DateTime? atualizadoEm,
    DateTime? deletadoEm,
  }) {
    return MateriaDisponivel(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      observacao: limparObservacao ? null : (observacao ?? this.observacao),
      criadoEm: criadoEm ?? this.criadoEm,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      deletadoEm: deletadoEm ?? this.deletadoEm,
    );
  }
}
