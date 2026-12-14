import 'package:material_ui/material_ui.dart';

import '../config/paleta.dart';
import 'status_presenca.dart';

/// Cores, ícones e textos usados na aba de equipe.
class PresencaVisual {
  PresencaVisual._();

  static Color cor(String status) {
    switch (status) {
      case StatusPresenca.disponivel:
        return Paleta.sucesso;
      case StatusPresenca.ausente:
        return Paleta.pendente;
      case StatusPresenca.naoPerturbar:
        return Paleta.erro;
      case StatusPresenca.invisivel:
      case StatusPresenca.offline:
      default:
        return const Color(0xFF7A8793);
    }
  }

  static IconData icone(String status) {
    switch (status) {
      case StatusPresenca.disponivel:
        return Icons.check_circle_rounded;
      case StatusPresenca.ausente:
        return Icons.schedule_rounded;
      case StatusPresenca.naoPerturbar:
        return Icons.do_not_disturb_on_rounded;
      case StatusPresenca.invisivel:
        return Icons.visibility_off_rounded;
      default:
        return Icons.cloud_off_rounded;
    }
  }

  /// Texto curto da ação, sem valores antigos/novos.
  static String acao(String tipo, String campo) {
    if (campo == 'criacao') return 'Adicionou';
    if (campo == 'exclusao') return 'Excluiu';
    if (campo == 'voto') return 'Votou na anotação';
    switch (tipo) {
      case 'modelo':
        return 'Alterou o modelo';
      case 'calcado':
        return 'Alterou o calçado';
      case 'parametro':
        return 'Alterou a ficha técnica';
      case 'injetora':
        return 'Alterou a máquina';
      case 'observacao':
        return 'Alterou a anotação';
      case 'material':
        return 'Alterou o material';
      case 'matriz':
      case 'registro_matriz':
        return 'Alterou a classificação';
      case 'configuracao':
        return 'Alterou a configuração';
      default:
        return 'Alterou um registro';
    }
  }

  static String complemento(String tipo, String campo) {
    if (campo == 'criacao') {
      switch (tipo) {
        case 'modelo':
          return 'um modelo';
        case 'calcado':
          return 'um calçado';
        case 'parametro':
          return 'uma ficha técnica';
        case 'injetora':
          return 'uma máquina';
        case 'observacao':
          return 'uma anotação';
        case 'material':
          return 'um material';
        default:
          return 'um registro';
      }
    }
    return '';
  }

  static IconData iconeAtividade(String tipo) {
    switch (tipo) {
      case 'modelo':
        return Icons.checkroom_rounded;
      case 'calcado':
        return Icons.straighten_rounded;
      case 'parametro':
        return Icons.tune_rounded;
      case 'injetora':
        return Icons.precision_manufacturing_rounded;
      case 'observacao':
        return Icons.forum_rounded;
      case 'material':
        return Icons.inventory_2_rounded;
      case 'matriz':
      case 'registro_matriz':
        return Icons.rule_rounded;
      case 'configuracao':
        return Icons.settings_rounded;
      default:
        return Icons.edit_note_rounded;
    }
  }
}
