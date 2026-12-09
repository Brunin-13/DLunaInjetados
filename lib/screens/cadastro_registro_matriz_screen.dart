import 'package:material_ui/material_ui.dart';
import '../models/calcado.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/registro_matriz.dart';
import '../services/db_service.dart';
import '../widgets/secao_formulario.dart';
import '../widgets/seletor_opcao.dart';

class CadastroRegistroMatrizScreen extends StatefulWidget {
  final Injetora? injetoraInicial;

  const CadastroRegistroMatrizScreen({super.key, this.injetoraInicial});

  @override
  State<CadastroRegistroMatrizScreen> createState() =>
      _CadastroRegistroMatrizScreenState();
}

class _CadastroRegistroMatrizScreenState
    extends State<CadastroRegistroMatrizScreen> {
  static const _classificacoes = ['Aprovada', 'Precisa de ajuste', 'Refugo'];

  final _descricaoController = TextEditingController();
  List<Injetora> _injetoras = [];
  List<ModeloSapato> _modelos = [];
  List<Calcado> _calcados = [];
  String? _injetoraId;
  String? _modeloId;
  String? _calcadoId;
  String _classificacao = _classificacoes.first;
  bool _carregando = true;
  bool _salvando = false;
  bool _carregandoModelos = false;
  bool _carregandoCalcados = false;
  int _consultaModelos = 0;
  int _consultaCalcados = 0;

  @override
  void initState() {
    super.initState();
    _inicializar();
  }

  @override
  void dispose() {
    _descricaoController.dispose();
    super.dispose();
  }

  Future<void> _inicializar() async {
    try {
      final injetoras = await DbService.instance.getInjetoras();
      final idInicial = widget.injetoraInicial?.id;
      final selecionada = injetoras.any((item) => item.id == idInicial)
          ? idInicial
          : null;
      if (!mounted) return;
      setState(() {
        _injetoras = injetoras;
        _injetoraId = selecionada;
        _carregando = false;
      });
      await _carregarModelos(selecionada);
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar as máquinas: $e')),
        );
      }
    }
  }

  Future<void> _carregarModelos(String? injetoraId) async {
    final consulta = ++_consultaModelos;
    setState(() {
      _carregandoModelos = true;
      _modelos = [];
      _modeloId = null;
      _calcados = [];
      _calcadoId = null;
    });

    try {
      final modelos = injetoraId == null
          ? await DbService.instance.getModelos()
          : await _modelosVinculadosAInjetora(injetoraId);
      if (!mounted || consulta != _consultaModelos) return;
      setState(() {
        _modelos = modelos;
        _carregandoModelos = false;
      });
    } catch (e) {
      if (!mounted || consulta != _consultaModelos) return;
      setState(() => _carregandoModelos = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Erro ao carregar modelos: $e')));
    }
  }

  Future<List<ModeloSapato>> _modelosVinculadosAInjetora(
    String injetoraId,
  ) async {
    final modeloIds = await DbService.instance.getModeloIdsVinculadosAInjetora(
      injetoraId,
    );
    if (modeloIds.isEmpty) return const [];
    final db = await DbService.instance.database;
    final placeholders = modeloIds.map((_) => '?').join(',');
    final maps = await db.query(
      'modelos_sapato',
      where: 'id IN ($placeholders) AND deletado_em IS NULL',
      whereArgs: modeloIds,
      orderBy: 'nome ASC',
    );
    return maps.map((map) => ModeloSapato.fromMap(map)).toList();
  }

  Future<void> _carregarCalcados(String modeloId) async {
    final consulta = ++_consultaCalcados;
    setState(() {
      _carregandoCalcados = true;
      _calcados = [];
      _calcadoId = null;
    });

    try {
      final calcados = await DbService.instance.getCalcadosPorModelo(modeloId);
      if (!mounted || consulta != _consultaCalcados) return;
      setState(() {
        _calcados = calcados;
        _carregandoCalcados = false;
      });
    } catch (e) {
      if (!mounted || consulta != _consultaCalcados) return;
      setState(() => _carregandoCalcados = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao carregar numerações: $e')),
      );
    }
  }

  void _selecionarInjetora(String valor) {
    final id = valor.isEmpty ? null : valor;
    if (id == _injetoraId) return;
    setState(() => _injetoraId = id);
    _carregarModelos(id);
  }

  void _selecionarModelo(String id) {
    if (id == _modeloId) return;
    setState(() => _modeloId = id);
    _carregarCalcados(id);
  }

  String? get _dicaModelos {
    if (_modelos.isNotEmpty) return null;
    if (_injetoraId != null) {
      return 'Esta máquina ainda não tem modelos vinculados. Selecione '
          '"Sem máquina" para ver todos ou vincule um modelo na aba Modelos.';
    }
    return 'Nenhum modelo cadastrado. Cadastre um modelo de calçado antes de '
        'classificar uma peça.';
  }

  Future<void> _salvar() async {
    if (_modeloId == null || _calcadoId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione o modelo e a numeração')),
      );
      return;
    }

    setState(() => _salvando = true);
    try {
      final agora = DateTime.now();
      final registro = RegistroMatriz(
        injetoraId: _injetoraId,
        modeloId: _modeloId!,
        calcadoId: _calcadoId!,
        classificacao: _classificacao,
        descricao: _descricaoController.text.trim().isEmpty
            ? null
            : _descricaoController.text.trim(),
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
        criadoEm: agora,
        atualizadoEm: agora,
      );
      await DbService.instance.inserirRegistroMatriz(registro);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao salvar classificação: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Classificar peça')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SecaoFormulario(
            titulo: 'Peça',
            icone: Icons.fact_check_outlined,
            descricao:
                'A máquina é opcional. Modelo e numeração identificam a peça.',
            filhos: [
              SeletorOpcao<String>(
                rotulo: 'Máquina (opcional)',
                valor: _injetoraId ?? '',
                icone: Icons.precision_manufacturing_outlined,
                tituloLista: 'Escolha a máquina',
                habilitado: !_salvando,
                opcoes: [
                  const OpcaoSeletor(
                    valor: '',
                    texto: 'Sem máquina',
                    icone: Icons.layers_clear_outlined,
                  ),
                  ..._injetoras.map(
                    (item) => OpcaoSeletor(
                      valor: item.id!,
                      texto: item.nome,
                      icone: Icons.precision_manufacturing_outlined,
                    ),
                  ),
                ],
                onChanged: _salvando ? (_) {} : _selecionarInjetora,
              ),
              const SizedBox(height: 14),
              SeletorOpcao<String>(
                rotulo: 'Modelo *',
                valor: _modeloId ?? '',
                icone: Icons.checkroom_outlined,
                tituloLista: 'Escolha o modelo',
                habilitado: !_salvando && _modelos.isNotEmpty,
                opcoes: _modelos
                    .map(
                      (item) => OpcaoSeletor(
                        valor: item.id!,
                        texto: item.nome,
                        icone: Icons.checkroom_outlined,
                      ),
                    )
                    .toList(),
                onChanged: _salvando ? (_) {} : _selecionarModelo,
              ),
              if (_carregandoModelos)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              if (_dicaModelos != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 4),
                  child: Text(
                    _dicaModelos!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.tertiary,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              SeletorOpcao<String>(
                rotulo: 'Numeração *',
                valor: _calcadoId ?? '',
                icone: Icons.straighten_outlined,
                tituloLista: 'Escolha a numeração',
                habilitado: !_salvando && _calcados.isNotEmpty,
                opcoes: _calcados
                    .map(
                      (item) => OpcaoSeletor(
                        valor: item.id!,
                        texto: item.numeracao,
                        icone: Icons.straighten_outlined,
                      ),
                    )
                    .toList(),
                onChanged: _salvando
                    ? (_) {}
                    : (id) => setState(() => _calcadoId = id),
              ),
              if (_carregandoCalcados)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
            ],
          ),
          SecaoFormulario(
            titulo: 'Resultado',
            icone: Icons.verified_outlined,
            descricao: 'Como esta peça foi avaliada.',
            filhos: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in _classificacoes)
                    ChoiceChip(
                      label: Text(item),
                      selected: _classificacao == item,
                      onSelected: _salvando
                          ? null
                          : (selecionado) {
                              if (selecionado) {
                                setState(() => _classificacao = item);
                              }
                            },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _descricaoController,
                maxLines: 3,
                enabled: !_salvando,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Descrição (opcional)',
                  hintText: 'Ex.: detalhe do defeito ou ajuste realizado',
                  prefixIcon: Icon(Icons.notes_outlined),
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: FilledButton.icon(
          onPressed: _salvando ? null : _salvar,
          icon: _salvando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_salvando ? 'Salvando...' : 'Salvar classificação'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ),
    );
  }
}
