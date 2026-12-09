import 'dart:async';

import 'package:material_ui/material_ui.dart';
import '../services/db_service.dart';
import '../services/recarga_por_aba.dart';
import '../models/historico.dart';
import '../widgets/esqueleto.dart';
import '../widgets/estado_vazio.dart';
import '../widgets/seletor_opcao.dart';
import 'historico_detalhe_screen.dart';
import 'package:intl/intl.dart';

class HistoricoScreen extends StatefulWidget {
  const HistoricoScreen({super.key});

  @override
  State<HistoricoScreen> createState() => _HistoricoScreenState();
}

class _HistoricoScreenState extends State<HistoricoScreen>
    with RecargaAoFicarVisivel<HistoricoScreen> {
  static const int _tamanhoPagina = 150;

  List<RegistroHistorico> _registros = [];
  bool _carregando = true;
  String _filtroTipo =
      'todos'; // todos, injetora, modelo, calcado, parametro, material
  String _filtroContexto = ''; // filtro livre por contexto
  int _limite = _tamanhoPagina;
  bool _temMais = false;
  bool _carregandoMais = false;
  int _consultaAtual = 0;
  Timer? _debounceBusca;
  final ScrollController _scrollController = ScrollController();

  @override
  int get indiceAba => 4;

  @override
  Future<void> recarregar() => _carregar();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_aoRolar);
    _carregar();
  }

  @override
  void dispose() {
    _debounceBusca?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _aoRolar() {
    if (!_scrollController.hasClients) return;
    final posicao = _scrollController.position;
    if (posicao.pixels < posicao.maxScrollExtent - 300) return;
    if (!_temMais || _carregandoMais) return;
    _carregar(mais: true);
  }

  void _buscarComEspera(String valor) {
    setState(() => _filtroContexto = valor);
    _debounceBusca?.cancel();
    _debounceBusca = Timer(const Duration(milliseconds: 300), () {
      _recarregarFiltros();
    });
  }

  void _recarregarFiltros() {
    _limite = _tamanhoPagina;
    _carregar();
  }

  Future<void> _carregar({bool mais = false}) async {
    final consulta = ++_consultaAtual;
    if (mais) {
      if (!mounted) return;
      setState(() => _carregandoMais = true);
      _limite += _tamanhoPagina;
    }
    String? tipo;
    if (_filtroTipo != 'todos') tipo = _filtroTipo;
    final registros = await DbService.instance.getHistorico(
      tipo: tipo,
      contexto: _filtroContexto.isEmpty ? null : _filtroContexto,
      limite: _limite,
    );
    if (!mounted || consulta != _consultaAtual) return;
    setState(() {
      _registros = registros;
      _carregando = false;
      _carregandoMais = false;
      _temMais = registros.length >= _limite;
    });
  }

  String _formatarData(DateTime data) {
    return DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(data);
  }

  IconData _iconeTipo(String tipo) {
    switch (tipo) {
      case 'injetora':
        return Icons.precision_manufacturing_rounded;
      case 'modelo':
        return Icons.checkroom_rounded;
      case 'calcado':
        return Icons.straighten_rounded;
      case 'parametro':
        return Icons.tune_rounded;
      case 'material':
        return Icons.science_rounded;
      default:
        return Icons.history_rounded;
    }
  }

  Color _corTipo(BuildContext context, String tipo) {
    final cores = Theme.of(context).colorScheme;
    switch (tipo) {
      case 'injetora':
        return cores.primary;
      case 'modelo':
        return cores.secondary;
      case 'calcado':
        return cores.tertiary;
      case 'parametro':
        return cores.error;
      case 'material':
        return cores.tertiary;
      default:
        return cores.onSurfaceVariant;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Atividade recente',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Acompanhe as alterações feitas no aplicativo',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Chip(
                avatar: const Icon(Icons.history_rounded, size: 17),
                label: Text('${_registros.length}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              SeletorOpcao<String>(
                rotulo: 'Filtrar por tipo',
                valor: _filtroTipo,
                icone: Icons.filter_list_rounded,
                tituloLista: 'Filtrar por tipo',
                opcoes: const [
                  OpcaoSeletor(
                    valor: 'todos',
                    texto: 'Todos os registros',
                    icone: Icons.apps_rounded,
                  ),
                  OpcaoSeletor(
                    valor: 'injetora',
                    texto: 'Injetoras',
                    icone: Icons.precision_manufacturing_rounded,
                  ),
                  OpcaoSeletor(
                    valor: 'modelo',
                    texto: 'Modelos',
                    icone: Icons.checkroom_rounded,
                  ),
                  OpcaoSeletor(
                    valor: 'calcado',
                    texto: 'Calçados',
                    icone: Icons.straighten_rounded,
                  ),
                  OpcaoSeletor(
                    valor: 'parametro',
                    texto: 'Parâmetros',
                    icone: Icons.tune_rounded,
                  ),
                  OpcaoSeletor(
                    valor: 'material',
                    texto: 'Materiais',
                    icone: Icons.science_rounded,
                  ),
                ],
                onChanged: (valor) {
                  setState(() => _filtroTipo = valor);
                  _recarregarFiltros();
                },
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: _buscarComEspera,
                decoration: InputDecoration(
                  hintText:
                      'Buscar por contexto (ex: "Injetora 03 · Modelo X · Calçado 38")',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  filled: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _carregando
              ? const EsqueletoLista()
              : _registros.isEmpty
              ? EstadoVazio(
                  icone: Icons.history_rounded,
                  titulo: 'Nenhum registro de alteração',
                  mensagem:
                      'As alterações feitas no aplicativo aparecem aqui '
                      'automaticamente.',
                  rotuloAcao: 'Atualizar',
                  iconeAcao: Icons.refresh_rounded,
                  onAcao: _carregar,
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: _registros.length,
                  itemBuilder: (context, index) {
                    final reg = _registros[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                        leading: CircleAvatar(
                          backgroundColor: _corTipo(
                            context,
                            reg.tipo,
                          ).withValues(alpha: 0.12),
                          child: Icon(
                            _iconeTipo(reg.tipo),
                            color: _corTipo(context, reg.tipo),
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                HistoricoDetalheScreen(registro: reg),
                          ),
                        ),
                        title: Text(
                          reg.nomeUsuario,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              '${reg.tabela} - ${reg.campo}',
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (reg.contexto != null &&
                                reg.contexto!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  reg.contexto!,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w500),
                                ),
                              ),
                            if (reg.valorAntigo != null ||
                                reg.valorNovo != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'De: ${reg.valorAntigo ?? '-'} → Para: ${reg.valorNovo ?? '-'}',
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              _formatarData(reg.dataHora),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
