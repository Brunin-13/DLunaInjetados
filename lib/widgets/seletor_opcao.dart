import 'package:material_ui/material_ui.dart';

/// Uma opção exibida pelo [SeletorOpcao].
class OpcaoSeletor<T> {
  final T valor;
  final String texto;
  final IconData? icone;
  final Color? cor;

  const OpcaoSeletor({
    required this.valor,
    required this.texto,
    this.icone,
    this.cor,
  });
}

/// Campo que mostra a opção escolhida e abre uma lista limpa ao tocar.
///
/// Segue o mesmo visual de [SeletorTagObservacao]: caixa arredondada,
/// ícone em destaque e a lista em uma folha inferior.
class SeletorOpcao<T> extends StatelessWidget {
  final T valor;
  final List<OpcaoSeletor<T>> opcoes;
  final ValueChanged<T> onChanged;
  final String? rotulo;
  final IconData? icone;
  final String? tituloLista;
  final bool habilitado;

  const SeletorOpcao({
    super.key,
    required this.valor,
    required this.opcoes,
    required this.onChanged,
    this.rotulo,
    this.icone,
    this.tituloLista,
    this.habilitado = true,
  });

  OpcaoSeletor<T>? get _selecionada {
    for (final opcao in opcoes) {
      if (opcao.valor == valor) return opcao;
    }
    return null;
  }

  Future<void> _abrirLista(BuildContext context) async {
    if (!habilitado) return;
    final escolhida = await showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ListaOpcoes<T>(
        titulo: tituloLista ?? rotulo ?? 'Escolha uma opção',
        opcoes: opcoes,
        valorAtual: valor,
        iconePadrao: icone,
      ),
    );
    if (escolhida != null) onChanged(escolhida);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final selecionada = _selecionada;
    final cor = selecionada?.cor ?? cores.primary;
    final iconeAtual = selecionada?.icone ?? icone;

    final campo = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: habilitado ? () => _abrirLista(context) : null,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: cores.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cores.outlineVariant),
          ),
          child: Row(
            children: [
              if (iconeAtual != null) ...[
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(iconeAtual, color: cor, size: 18),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  selecionada?.texto ?? 'Selecione',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: habilitado
                        ? cores.onSurface
                        : cores.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
              Icon(
                Icons.unfold_more_rounded,
                color: habilitado
                    ? cores.onSurfaceVariant
                    : cores.onSurfaceVariant.withValues(alpha: 0.5),
              ),
            ],
          ),
        ),
      ),
    );

    if (rotulo == null || rotulo!.isEmpty) return campo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            rotulo!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cores.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        campo,
      ],
    );
  }
}

class _ListaOpcoes<T> extends StatelessWidget {
  final String titulo;
  final List<OpcaoSeletor<T>> opcoes;
  final T valorAtual;
  final IconData? iconePadrao;

  const _ListaOpcoes({
    required this.titulo,
    required this.opcoes,
    required this.valorAtual,
    this.iconePadrao,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                child: Text(
                  titulo,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final opcao in opcoes)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        selected: opcao.valor == valorAtual,
                        selectedTileColor: cores.primaryContainer.withValues(
                          alpha: 0.5,
                        ),
                        leading: (opcao.icone ?? iconePadrao) == null
                            ? null
                            : Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: (opcao.cor ?? cores.primary)
                                      .withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  opcao.icone ?? iconePadrao,
                                  color: opcao.cor ?? cores.primary,
                                  size: 18,
                                ),
                              ),
                        title: Text(
                          opcao.texto,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        trailing: opcao.valor == valorAtual
                            ? Icon(Icons.check_rounded, color: cores.primary)
                            : null,
                        onTap: () => Navigator.pop(context, opcao.valor),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
