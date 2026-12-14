import 'package:material_ui/material_ui.dart';

import '../models/funcao_membro.dart';

/// Pílula com a tag de função do membro (Chefe, Misturador ou Auxiliar).
class ChipFuncao extends StatelessWidget {
  const ChipFuncao({super.key, required this.funcao, this.compacto = false});

  final FuncaoMembro funcao;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    final cor = funcao.cor;
    return Chip(
      avatar: Icon(funcao.icone, size: compacto ? 14 : 18, color: cor),
      label: Text(funcao.rotulo),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: compacto ? 11 : null,
        color: cor,
      ),
      backgroundColor: cor.withValues(alpha: 0.12),
      side: BorderSide(color: cor.withValues(alpha: 0.35)),
      visualDensity: compacto ? VisualDensity.compact : null,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: compacto ? const EdgeInsets.symmetric(horizontal: 4) : null,
    );
  }
}
