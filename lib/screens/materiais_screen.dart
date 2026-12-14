import 'package:material_ui/material_ui.dart';
import '../models/material_modelo.dart';
import '../models/modelo_sapato.dart';
import '../services/db_service.dart';
import '../services/recarga_por_aba.dart';
import '../services/sync_service.dart';
import '../utils/haptics.dart';
import '../utils/exclusao.dart';
import '../widgets/desfazer_snackbar.dart';
import '../widgets/esqueleto.dart';
import '../widgets/estado_vazio.dart';
import '../widgets/seletor_opcao.dart';
import 'cadastro_material_screen.dart';
import 'categorias_materiais_screen.dart';

class MateriaisScreen extends StatefulWidget {
  const MateriaisScreen({super.key});

  @override
  State<MateriaisScreen> createState() => _MateriaisScreenState();
}

class _MateriaisScreenState extends State<MateriaisScreen>
    with RecargaAoFicarVisivel<MateriaisScreen> {
  List<ModeloSapato> _modelos = [];
  List<MaterialModelo> _materiais = [];
  bool _carregando = true;
  String _modeloFiltro = 'todos';
  String _busca = '';
  int _secao = 0;
  Object? _erro;

  @override
  int get indiceAba => 5;

  @override
  Future<void> recarregar() => _carregar();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final modelos = await DbService.instance.getModelos();
      final materiais = await DbService.instance.getMateriais(
        modeloId: _modeloFiltro == 'todos' ? null : _modeloFiltro,
      );
      if (!mounted) return;
      setState(() {
        _modelos = modelos;
        _materiais = materiais;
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

  Future<void> _abrirCadastro({MaterialModelo? material}) async {
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CadastroMaterialScreen(
          material: material,
          modeloIdInicial:
              material?.modeloId ??
              (_modeloFiltro == 'todos' ? null : _modeloFiltro),
        ),
      ),
    );
    if (salvo == true && mounted) {
      await _carregar();
      await _sincronizarEmBackground();
    }
  }

  Future<void> _excluir(MaterialModelo material) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'materiais',
      id: material.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final modelosEncontrados = _modelos
        .where((modelo) => modelo.id == material.modeloId)
        .map((modelo) => modelo.nome);
    final modeloNome = modelosEncontrados.isEmpty
        ? null
        : modelosEncontrados.first;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover material'),
        content: Text('Deseja remover "${material.titulo}"?'),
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
      await DbService.instance.excluirMaterial(material.id!);
      await DbService.instance.adicionarHistorico(
        tipo: 'material',
        tabela: 'materiais',
        registroId: material.id!,
        campo: 'exclusao',
        valorAntigo: material.titulo,
        contexto: [
          if (modeloNome != null) modeloNome,
          material.titulo,
        ].join(' · '),
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
      await _carregar();
      if (!mounted) return;
      mostrarSnackComDesfazer(
        context,
        mensagem: '"${material.titulo}" removido.',
        onDesfazer: () async {
          await DbService.instance.restaurarMaterial(material.id!);
          await _carregar();
          await _sincronizarEmBackground();
        },
      );
      await _sincronizarEmBackground();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível remover o material: $erro')),
      );
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;
      final resultado = await SyncService.instance.sincronizar(
        nomeUsuario: nome,
      );
      if (mounted && resultado['sucesso'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Alteração de material salva no aparelho; sincronização pendente: '
              '${resultado['mensagem']}',
            ),
          ),
        );
      }
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Alteração de material salva no aparelho; erro ao sincronizar: $erro',
          ),
        ),
      );
    }
  }

  String _formatar(double valor) => valor == valor.toInt()
      ? valor.toInt().toString()
      : valor.toStringAsFixed(2);

  Future<void> _expandir(MaterialModelo material, String modeloNome) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        final cores = Theme.of(context).colorScheme;
        final estiloTitulo = Theme.of(context).textTheme.headlineLarge;
        final estiloModelo = Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(color: cores.onSurfaceVariant);
        final estiloRotulo = Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(color: cores.onSurfaceVariant);
        final estiloValor = Theme.of(
          context,
        ).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700);

        Widget linha(String rotulo, String valor) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(rotulo, style: estiloRotulo),
                Text(valor, style: estiloValor),
              ],
            ),
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(material.titulo, style: estiloTitulo),
                const SizedBox(height: 4),
                Text(modeloNome, style: estiloModelo),
                const SizedBox(height: 4),
                if ((material.numeracao ?? '').isNotEmpty)
                  Text('Numeração ${material.numeracao}', style: estiloModelo),
                const Divider(height: 32),
                linha(
                  'Densidade',
                  '${_formatar(material.densidadeGcm3)} g/cm³',
                ),
                linha('Volume', '${_formatar(material.volumeCm3)} cm³'),
                linha('Peso', '${_formatar(material.pesoGramas)} g'),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'Fechar',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                icon: Icon(Icons.science_rounded),
                label: Text(
                  'Materiais',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.category_rounded),
                label: Text(
                  'Categorizar Mat.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            selected: {_secao},
            onSelectionChanged: (selecao) =>
                setState(() => _secao = selecao.first),
            showSelectedIcon: false,
            expandedInsets: EdgeInsets.zero,
          ),
        ),
        Expanded(
          child: _secao == 0
              ? _conteudoMateriais()
              : const CategoriasMateriaisConteudo(),
        ),
      ],
    );
  }

  Widget _conteudoMateriais() {
    final nomePorModelo = {
      for (final modelo in _modelos)
        if (modelo.id != null) modelo.id!: modelo.nome,
    };

    if (_carregando) {
      return const EsqueletoLista();
    }

    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 48),
              const SizedBox(height: 12),
              const Text('Não foi possível carregar os materiais.'),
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

    final termo = _busca.trim().toLowerCase();
    final itens = termo.isEmpty
        ? _materiais
        : _materiais.where((material) {
            final modelo = nomePorModelo[material.modeloId] ?? '';
            return material.titulo.toLowerCase().contains(termo) ||
                modelo.toLowerCase().contains(termo) ||
                (material.numeracao ?? '').toLowerCase().contains(termo);
          }).toList();
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Icon(
                Icons.science_rounded,
                color: Theme.of(context).colorScheme.primary,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Densidade dos materiais',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Materiais cadastrados em cada modelo',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SeletorOpcao<String>(
            rotulo: 'Filtrar por modelo',
            valor: _modeloFiltro,
            icone: Icons.checkroom_rounded,
            tituloLista: 'Filtrar por modelo',
            opcoes: [
              const OpcaoSeletor(
                valor: 'todos',
                texto: 'Todos os modelos',
                icone: Icons.apps_rounded,
              ),
              ..._modelos.map(
                (modelo) => OpcaoSeletor(
                  valor: modelo.id!,
                  texto: modelo.nome,
                  icone: Icons.checkroom_outlined,
                ),
              ),
            ],
            onChanged: (valor) {
              setState(() {
                _modeloFiltro = valor;
                _carregando = true;
              });
              _carregar();
            },
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (valor) => setState(() => _busca = valor),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar material, modelo ou numeração',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _busca.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () => setState(() => _busca = ''),
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (_modelos.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Cadastre um modelo antes de adicionar materiais.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else if (itens.isEmpty)
            SizedBox(
              height: 300,
              child: EstadoVazio(
                icone: _busca.isEmpty
                    ? Icons.science_rounded
                    : Icons.search_off_rounded,
                titulo: _busca.isEmpty
                    ? 'Nenhum material para este filtro'
                    : 'Nenhum material encontrado',
                mensagem: _busca.isEmpty
                    ? 'Ajuste o filtro acima ou cadastre um novo material '
                          'para este modelo.'
                    : 'Nada corresponde a "${_busca.trim()}". Tente outro '
                          'termo ou limpe a busca.',
              ),
            )
          else
            ...itens.map((material) {
              final modeloNome =
                  nomePorModelo[material.modeloId] ?? 'Modelo removido';
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer,
                    child: Icon(
                      Icons.science_rounded,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(
                    material.titulo,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '$modeloNome'
                      '${(material.numeracao ?? '').isEmpty ? '' : ' · Nº ${material.numeracao}'}\n'
                      'Densidade: ${_formatar(material.densidadeGcm3)} g/cm³ · '
                      'Volume: ${_formatar(material.volumeCm3)} cm³ · '
                      'Peso: ${_formatar(material.pesoGramas)} g',
                    ),
                  ),
                  isThreeLine: true,
                  trailing: PopupMenuButton<String>(
                    onSelected: (acao) {
                      if (acao == 'expandir') {
                        _expandir(material, modeloNome);
                      }
                      if (acao == 'editar') _abrirCadastro(material: material);
                      if (acao == 'excluir') _excluir(material);
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'expandir',
                        child: ListTile(
                          leading: Icon(Icons.zoom_out_map_rounded),
                          title: Text('Expandir'),
                        ),
                      ),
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
}
