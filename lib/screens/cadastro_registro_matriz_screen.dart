import 'package:material_ui/material_ui.dart';
import '../models/calcado.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/registro_matriz.dart';
import '../services/db_service.dart';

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
      if (mounted) {
        setState(() {
          _injetoras = injetoras;
          _injetoraId = selecionada;
          _carregando = false;
        });
      }
      if (selecionada != null) await _carregarModelos(selecionada);
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar máquinas: $e')),
        );
      }
    }
  }

  Future<void> _carregarModelos(String injetoraId) async {
    try {
      final modeloIds = await DbService.instance
          .getModeloIdsVinculadosAInjetora(injetoraId);
      if (modeloIds.isEmpty) {
        if (mounted) setState(() => _modelos = []);
        return;
      }
      final db = await DbService.instance.database;
      final placeholders = modeloIds.map((_) => '?').join(',');
      final maps = await db.query(
        'modelos_sapato',
        where: 'id IN ($placeholders) AND deletado_em IS NULL',
        whereArgs: modeloIds,
        orderBy: 'nome ASC',
      );
      if (mounted) {
        setState(() {
          _modelos = maps.map((map) => ModeloSapato.fromMap(map)).toList();
          _modeloId = null;
          _calcados = [];
          _calcadoId = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erro ao carregar modelos: $e')));
      }
    }
  }

  Future<void> _carregarCalcados(String modeloId) async {
    try {
      final calcados = await DbService.instance.getCalcadosPorModelo(modeloId);
      if (mounted) {
        setState(() {
          _calcados = calcados;
          _calcadoId = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar numerações: $e')),
        );
      }
    }
  }

  Future<void> _salvar() async {
    if (_injetoraId == null || _modeloId == null || _calcadoId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecione a máquina, o modelo e a numeração'),
        ),
      );
      return;
    }

    setState(() => _salvando = true);
    try {
      final agora = DateTime.now();
      final registro = RegistroMatriz(
        injetoraId: _injetoraId!,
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
      body: _injetoras.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Cadastre uma máquina antes de usar a Matriz.'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // A chave força o campo a ser recriado quando o valor muda:
                // sem ela, trocar de máquina mantinha na tela um modelo ou
                // numeração que já não existe na lista.
                DropdownButtonFormField<String>(
                  key: ValueKey('matriz_injetora_$_injetoraId'),
                  initialValue: _injetoraId,
                  decoration: const InputDecoration(
                    labelText: 'Máquina',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.factory),
                  ),
                  items: _injetoras
                      .map(
                        (item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(item.nome),
                        ),
                      )
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    setState(() {
                      _injetoraId = id;
                      _modelos = [];
                      _modeloId = null;
                      _calcados = [];
                      _calcadoId = null;
                    });
                    _carregarModelos(id);
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('matriz_modelo_$_modeloId'),
                  initialValue: _modeloId,
                  decoration: const InputDecoration(
                    labelText: 'Modelo',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.checkroom),
                  ),
                  items: _modelos
                      .map(
                        (item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(item.nome),
                        ),
                      )
                      .toList(),
                  onChanged: _modelos.isEmpty
                      ? null
                      : (id) {
                          if (id == null) return;
                          setState(() {
                            _modeloId = id;
                            _calcados = [];
                            _calcadoId = null;
                          });
                          _carregarCalcados(id);
                        },
                ),
                if (_injetoraId != null && _modelos.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6, left: 8),
                    child: Text(
                      'Vincule um modelo à máquina na aba Modelos.',
                      style: TextStyle(color: Colors.orange),
                    ),
                  ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('matriz_calcado_$_calcadoId'),
                  initialValue: _calcadoId,
                  decoration: const InputDecoration(
                    labelText: 'Numeração',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.tag),
                  ),
                  items: _calcados
                      .map(
                        (item) => DropdownMenuItem(
                          value: item.id,
                          child: Text(item.numeracao),
                        ),
                      )
                      .toList(),
                  onChanged: _calcados.isEmpty
                      ? null
                      : (id) => setState(() => _calcadoId = id),
                ),
                const SizedBox(height: 24),
                Text(
                  'Classificação',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in _classificacoes)
                      ChoiceChip(
                        label: Text(item),
                        selected: _classificacao == item,
                        onSelected: (selecionado) {
                          if (selecionado) {
                            setState(() => _classificacao = item);
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _descricaoController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Descrição (opcional)',
                    hintText: 'Ex.: detalhe do defeito ou ajuste realizado',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.notes),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: _salvando ? null : _salvar,
                    icon: const Icon(Icons.save),
                    label: Text(
                      _salvando ? 'Salvando...' : 'Salvar classificação',
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
