import 'package:material_ui/material_ui.dart';
import '../models/categoria_material.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../utils/haptics.dart';
import '../utils/exclusao.dart';
import '../widgets/desfazer_snackbar.dart';
import '../widgets/esqueleto.dart';

/// Catálogo de categorias de material da empresa.
///
/// Duas abas:
/// - **Categorias**: cada categoria agrupa matérias e seus percentuais de
///   composição (ex.: "Pigmento · 2,5%", "Virgem · 6%").
/// - **Matérias**: lista simples das matérias-primas disponíveis na empresa.
/// Conteúdo do catálogo de categorias de material.
///
/// Feito para ser embutido dentro da aba **Materiais** (sem Scaffold/AppBar
/// próprios). Mostra as abas internas "Categorias" e "Matérias".
class CategoriasMateriaisConteudo extends StatefulWidget {
  const CategoriasMateriaisConteudo({super.key});

  @override
  State<CategoriasMateriaisConteudo> createState() =>
      _CategoriasMateriaisConteudoState();
}

class _CategoriasMateriaisConteudoState
    extends State<CategoriasMateriaisConteudo> {
  List<CategoriaMaterial> _categorias = [];
  List<MateriaDisponivel> _materias = [];
  bool _carregando = true;
  Object? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final categorias = await DbService.instance.getCategoriasMaterial();
      final materias = await DbService.instance.getMateriasDisponiveis();
      if (!mounted) return;
      setState(() {
        _categorias = categorias;
        _materias = materias;
        _carregando = false;
        _erro = null;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = erro;
      });
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;
      await SyncService.instance.sincronizar(nomeUsuario: nome);
    } catch (_) {
      // A alteração fica salva no aparelho e sincroniza na próxima tentativa.
    }
  }

  String _formatarPercentual(double? valor) {
    if (valor == null) return 'sem percentual';
    final texto = valor == valor.toInt()
        ? valor.toInt().toString()
        : valor.toStringAsFixed(2).replaceAll('.', ',');
    return '$texto%';
  }

  // ---------------------------------------------------------------------------
  // Categorias
  // ---------------------------------------------------------------------------

  Future<void> _salvarCategoria({CategoriaMaterial? categoria}) async {
    final nome = await _pedirTexto(
      titulo: categoria == null ? 'Nova categoria' : 'Editar categoria',
      rotulo: 'Nome da categoria',
      valorInicial: categoria?.nome,
      dica: 'Ex.: Composição do material',
    );
    if (nome == null || !mounted) return;
    final limpo = nome.trim();
    if (limpo.isEmpty) return;

    try {
      if (categoria == null) {
        await DbService.instance.inserirCategoriaMaterial(
          CategoriaMaterial(nome: limpo),
        );
      } else {
        await DbService.instance.atualizarCategoriaMaterial(
          categoria.copyWith(nome: limpo, atualizadoEm: DateTime.now()),
        );
      }
      await _carregar();
      await _sincronizarEmBackground();
    } catch (erro) {
      if (!mounted) return;
      _avisar('Não foi possível salvar a categoria: $erro');
    }
  }

  Future<void> _excluirCategoria(CategoriaMaterial categoria) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'categorias_material',
      id: categoria.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover categoria'),
        content: Text(
          'Deseja remover "${categoria.nome}" e todas as suas matérias?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    try {
      await Haptico.medio();
      await DbService.instance.excluirCategoriaMaterial(categoria.id!);
      await _carregar();
      if (!mounted) return;
      mostrarSnackComDesfazer(
        context,
        mensagem: 'Categoria "${categoria.nome}" removida.',
        onDesfazer: () async {
          await DbService.instance.restaurarCategoriaMaterial(categoria.id!);
          await _carregar();
          await _sincronizarEmBackground();
        },
      );
      await _sincronizarEmBackground();
    } catch (erro) {
      if (!mounted) return;
      _avisar('Não foi possível remover a categoria: $erro');
    }
  }

  Future<void> _abrirSubcategorias(CategoriaMaterial categoria) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _SubcategoriasSheet(
        categoria: categoria,
        formatarPercentual: _formatarPercentual,
        aoAlterar: _carregar,
        aoSincronizar: _sincronizarEmBackground,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Matérias disponíveis
  // ---------------------------------------------------------------------------

  Future<void> _salvarMateria({MateriaDisponivel? materia}) async {
    final resultado = await _pedirMateria(materia: materia);
    if (resultado == null || !mounted) return;

    try {
      if (materia == null) {
        await DbService.instance.inserirMateriaDisponivel(
          MateriaDisponivel(nome: resultado.$1, observacao: resultado.$2),
        );
      } else {
        await DbService.instance.atualizarMateriaDisponivel(
          materia.copyWith(
            nome: resultado.$1,
            observacao: resultado.$2,
            limparObservacao: resultado.$2 == null,
            atualizadoEm: DateTime.now(),
          ),
        );
      }
      await _carregar();
      await _sincronizarEmBackground();
    } catch (erro) {
      if (!mounted) return;
      _avisar('Não foi possível salvar a matéria: $erro');
    }
  }

  Future<void> _excluirMateria(MateriaDisponivel materia) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'materias_disponiveis',
      id: materia.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover matéria'),
        content: Text('Deseja remover "${materia.nome}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    try {
      await Haptico.medio();
      await DbService.instance.excluirMateriaDisponivel(materia.id!);
      await _carregar();
      if (!mounted) return;
      mostrarSnackComDesfazer(
        context,
        mensagem: 'Matéria "${materia.nome}" removida.',
        onDesfazer: () async {
          await DbService.instance.restaurarMateriaDisponivel(materia.id!);
          await _carregar();
          await _sincronizarEmBackground();
        },
      );
      await _sincronizarEmBackground();
    } catch (erro) {
      if (!mounted) return;
      _avisar('Não foi possível remover a matéria: $erro');
    }
  }

  // ---------------------------------------------------------------------------
  // Diálogos
  // ---------------------------------------------------------------------------

  Future<String?> _pedirTexto({
    required String titulo,
    required String rotulo,
    String? valorInicial,
    String? dica,
  }) {
    final controlador = TextEditingController(text: valorInicial ?? '');
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: controlador,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: rotulo, hintText: dica),
          onSubmitted: (valor) => Navigator.pop(context, valor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controlador.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  Future<(String, String?)?> _pedirMateria({MateriaDisponivel? materia}) {
    final nomeControlador = TextEditingController(text: materia?.nome ?? '');
    final obsControlador = TextEditingController(
      text: materia?.observacao ?? '',
    );
    return showDialog<(String, String?)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(materia == null ? 'Nova matéria' : 'Editar matéria'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nomeControlador,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nome da matéria',
                hintText: 'Ex.: Polipropileno virgem',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: obsControlador,
              textCapitalization: TextCapitalization.sentences,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observação (opcional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final nome = nomeControlador.text.trim();
              if (nome.isEmpty) return;
              final obs = obsControlador.text.trim();
              Navigator.pop(context, (nome, obs.isEmpty ? null : obs));
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  void _avisar(String mensagem) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensagem)));
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.category_rounded), text: 'Categorias'),
                Tab(icon: Icon(Icons.inventory_2_rounded), text: 'Matérias'),
              ],
            ),
          ),
          Expanded(
            child: _carregando
                ? const EsqueletoLista()
                : _erro != null
                ? _telaErro()
                : TabBarView(children: [_abaCategorias(), _abaMaterias()]),
          ),
        ],
      ),
    );
  }

  Widget _telaErro() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 48),
            const SizedBox(height: 12),
            const Text('Não foi possível carregar as categorias.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _carregando = true);
                _carregar();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _abaCategorias() {
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _cabecalho(
            icone: Icons.category_rounded,
            titulo: 'Categorias e percentuais',
            descricao:
                'Agrupe as matérias e informe o percentual de cada uma na '
                'composição.',
            botao: FilledButton.icon(
              onPressed: () => _salvarCategoria(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nova categoria'),
            ),
          ),
          const SizedBox(height: 16),
          if (_categorias.isEmpty)
            _vazio(
              icone: Icons.category_outlined,
              texto: 'Nenhuma categoria cadastrada ainda.',
            )
          else
            ..._categorias.map((categoria) {
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer,
                    child: Icon(
                      Icons.category_rounded,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(
                    categoria.nome,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Toque para ver as matérias e %'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (acao) {
                      if (acao == 'editar') {
                        _salvarCategoria(categoria: categoria);
                      }
                      if (acao == 'excluir') _excluirCategoria(categoria);
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'editar',
                        child: ListTile(
                          leading: Icon(Icons.edit_rounded),
                          title: Text('Editar'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'excluir',
                        child: ListTile(
                          leading: Icon(Icons.delete_rounded),
                          title: Text('Remover'),
                        ),
                      ),
                    ],
                  ),
                  onTap: () => _abrirSubcategorias(categoria),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _abaMaterias() {
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _cabecalho(
            icone: Icons.inventory_2_rounded,
            titulo: 'Matérias disponíveis',
            descricao: 'Matérias-primas que a empresa tem disponíveis.',
            botao: FilledButton.icon(
              onPressed: () => _salvarMateria(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nova matéria'),
            ),
          ),
          const SizedBox(height: 16),
          if (_materias.isEmpty)
            _vazio(
              icone: Icons.inventory_2_outlined,
              texto: 'Nenhuma matéria cadastrada ainda.',
            )
          else
            ..._materias.map((materia) {
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.tertiaryContainer,
                    child: Icon(
                      Icons.inventory_2_rounded,
                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                    ),
                  ),
                  title: Text(
                    materia.nome,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: (materia.observacao ?? '').isEmpty
                      ? null
                      : Text(materia.observacao!),
                  trailing: PopupMenuButton<String>(
                    onSelected: (acao) {
                      if (acao == 'editar') _salvarMateria(materia: materia);
                      if (acao == 'excluir') _excluirMateria(materia);
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'editar',
                        child: ListTile(
                          leading: Icon(Icons.edit_rounded),
                          title: Text('Editar'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'excluir',
                        child: ListTile(
                          leading: Icon(Icons.delete_rounded),
                          title: Text('Remover'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _cabecalho({
    required IconData icone,
    required String titulo,
    required String descricao,
    required Widget botao,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icone, color: Theme.of(context).colorScheme.primary, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titulo,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    descricao,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        botao,
      ],
    );
  }

  Widget _vazio({required IconData icone, required String texto}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(
              icone,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(texto, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Folha inferior com as subcategorias (matérias e percentuais) de uma categoria
// -----------------------------------------------------------------------------

class _SubcategoriasSheet extends StatefulWidget {
  final CategoriaMaterial categoria;
  final String Function(double?) formatarPercentual;
  final Future<void> Function() aoAlterar;
  final Future<void> Function() aoSincronizar;

  const _SubcategoriasSheet({
    required this.categoria,
    required this.formatarPercentual,
    required this.aoAlterar,
    required this.aoSincronizar,
  });

  @override
  State<_SubcategoriasSheet> createState() => _SubcategoriasSheetState();
}

class _SubcategoriasSheetState extends State<_SubcategoriasSheet> {
  List<SubcategoriaMaterial> _itens = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final itens = await DbService.instance.getSubcategoriasMaterial(
      widget.categoria.id!,
    );
    if (!mounted) return;
    setState(() {
      _itens = itens;
      _carregando = false;
    });
    await widget.aoAlterar();
  }

  Future<void> _sincronizar() async {
    await widget.aoSincronizar();
  }

  Future<void> _salvar({SubcategoriaMaterial? item}) async {
    final resultado = await _pedirSubcategoria(item: item);
    if (resultado == null || !mounted) return;

    try {
      if (item == null) {
        await DbService.instance.inserirSubcategoriaMaterial(
          SubcategoriaMaterial(
            categoriaId: widget.categoria.id!,
            nome: resultado.$1,
            percentual: resultado.$2,
          ),
        );
      } else {
        await DbService.instance.atualizarSubcategoriaMaterial(
          item.copyWith(
            nome: resultado.$1,
            percentual: resultado.$2,
            limparPercentual: resultado.$2 == null,
            atualizadoEm: DateTime.now(),
          ),
        );
      }
      await _carregar();
      await _sincronizar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Não foi possível salvar: $erro')));
    }
  }

  Future<void> _excluir(SubcategoriaMaterial item) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'subcategorias_material',
      id: item.id!,
    )) {
      return;
    }
    try {
      await Haptico.medio();
      await DbService.instance.excluirSubcategoriaMaterial(item.id!);
      await _carregar();
      if (!mounted) return;
      mostrarSnackComDesfazer(
        context,
        mensagem: '"${item.nome}" removida.',
        onDesfazer: () async {
          await DbService.instance.restaurarSubcategoriaMaterial(item.id!);
          await _carregar();
          await _sincronizar();
        },
      );
      await _sincronizar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível remover: $erro')),
      );
    }
  }

  Future<(String, double?)?> _pedirSubcategoria({SubcategoriaMaterial? item}) {
    final nomeControlador = TextEditingController(text: item?.nome ?? '');
    final percentualControlador = TextEditingController(
      text: item?.percentual == null
          ? ''
          : item!.percentual!.toString().replaceAll('.', ','),
    );
    return showDialog<(String, double?)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item == null ? 'Nova matéria' : 'Editar matéria'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nomeControlador,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Matéria',
                hintText: 'Ex.: Pigmento',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: percentualControlador,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Percentual na composição',
                hintText: 'Ex.: 2,5',
                suffixText: '%',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final nome = nomeControlador.text.trim();
              if (nome.isEmpty) return;
              final textoPercentual = percentualControlador.text
                  .trim()
                  .replaceAll(',', '.');
              final percentual = textoPercentual.isEmpty
                  ? null
                  : double.tryParse(textoPercentual);
              Navigator.pop(context, (nome, percentual));
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.categoria.nome,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Text('Matérias e percentuais da composição'),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _salvar(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Adicionar'),
                ),
              ],
            ),
            const Divider(height: 24),
            if (_carregando)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_itens.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text('Nenhuma matéria nesta categoria ainda.'),
                ),
              )
            else
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: _itens.length,
                    itemBuilder: (context, index) {
                      final item = _itens[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.science_rounded),
                        title: Text(item.nome),
                        subtitle: Text(
                          widget.formatarPercentual(item.percentual),
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (acao) {
                            if (acao == 'editar') _salvar(item: item);
                            if (acao == 'excluir') _excluir(item);
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'editar',
                              child: Text('Editar'),
                            ),
                            PopupMenuItem(
                              value: 'excluir',
                              child: Text('Remover'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
