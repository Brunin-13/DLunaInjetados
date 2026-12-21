import 'package:material_ui/material_ui.dart';

import '../models/observacao.dart';

/// Cor de cada tag do mural.
Color corTagObservacao(BuildContext context, String tag) {
  switch (tag) {
    case 'Urgente':
      return Colors.red;
    case 'Produção':
      return Colors.blue;
    case 'Qualidade':
      return Colors.green;
    case 'Manutenção':
      return Colors.orange;
    case 'Segurança':
      return Colors.purple;
    case 'Ideia':
      return Colors.teal;
    default:
      return Theme.of(context).colorScheme.primary;
  }
}

/// Ícone de cada tag do mural.
IconData iconeTagObservacao(String tag) {
  switch (tag) {
    case 'Urgente':
      return Icons.priority_high_rounded;
    case 'Produção':
      return Icons.precision_manufacturing_outlined;
    case 'Qualidade':
      return Icons.verified_outlined;
    case 'Manutenção':
      return Icons.build_outlined;
    case 'Segurança':
      return Icons.health_and_safety_outlined;
    case 'Ideia':
      return Icons.lightbulb_outline;
    default:
      return Icons.sticky_note_2_outlined;
  }
}

/// Campo que mostra a tag escolhida e abre uma lista limpa ao tocar.
class SeletorTagObservacao extends StatelessWidget {
  final String valor;
  final ValueChanged<String> onChanged;

  /// Tags ordenadas por uso recente (mais recentes primeiro). As que não
  /// estiverem aqui aparecem na seção "Outras".
  final List<String> tagsRecentes;

  const SeletorTagObservacao({
    super.key,
    required this.valor,
    required this.onChanged,
    this.tagsRecentes = const [],
  });

  Future<void> _abrirLista(BuildContext context) async {
    final escolhida = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ListaTags(
        valorAtual: valor,
        tagsRecentes: tagsRecentes,
      ),
    );
    if (escolhida != null) onChanged(escolhida);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final cor = corTagObservacao(context, valor);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _abrirLista(context),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: cores.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cores.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(iconeTagObservacao(valor), color: cor, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  valor,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Icon(Icons.unfold_more_rounded, color: cores.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListaTags extends StatelessWidget {
  final String valorAtual;
  final List<String> tagsRecentes;

  const _ListaTags({required this.valorAtual, required this.tagsRecentes});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;

    // 5 tags mais usadas recentemente primeiro; o restante em "Outras".
    final recentes = <String>[];
    for (final tag in tagsRecentes) {
      if (Observacao.tags.contains(tag) && !recentes.contains(tag)) {
        recentes.add(tag);
      }
      if (recentes.length >= 5) break;
    }
    // Completa com tags padrão caso ainda haja menos de 5 recentes.
    for (final tag in Observacao.tags) {
      if (recentes.length >= 5) break;
      if (!recentes.contains(tag)) recentes.add(tag);
    }
    final outras = Observacao.tags.where((t) => !recentes.contains(t)).toList();

    Widget itemTag(String tag) {
      final selecionada = tag == valorAtual;
      return ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        selected: selecionada,
        selectedTileColor: cores.primaryContainer.withValues(alpha: 0.5),
        leading: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: corTagObservacao(context, tag).withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(
            iconeTagObservacao(tag),
            color: corTagObservacao(context, tag),
            size: 18,
          ),
        ),
        title: Text(tag, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing:
            selecionada ? Icon(Icons.check_rounded, color: cores.primary) : null,
        onTap: () => Navigator.pop(context, tag),
      );
    }

    Widget titulo(String texto) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
        child: Text(
          texto,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: cores.onSurfaceVariant,
              ),
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                child: Text(
                  'Escolha a tag',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              titulo('Recentes'),
              for (final tag in recentes) itemTag(tag),
              if (outras.isNotEmpty) ...[
                const SizedBox(height: 4),
                titulo('Outras'),
                for (final tag in outras) itemTag(tag),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
