import 'package:material_ui/material_ui.dart';

/// Agrupa campos de um formulário em uma seção com título e ícone.
///
/// Em vez de uma pilha de campos soltos, o formulário fica dividido em blocos
/// ("Identificação", "Medidas"...), o que deixa o preenchimento mais claro.
class SecaoFormulario extends StatelessWidget {
  final String titulo;
  final IconData icone;
  final String? descricao;
  final List<Widget> filhos;

  const SecaoFormulario({
    super.key,
    required this.titulo,
    required this.icone,
    this.descricao,
    required this.filhos,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: cores.primaryContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icone, size: 19, color: cores.onPrimaryContainer),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (descricao != null)
                        Text(
                          descricao!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cores.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...filhos,
          ],
        ),
      ),
    );
  }
}
