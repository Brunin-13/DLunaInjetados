import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/configuracao_geral.dart';
import '../services/db_service.dart';
import '../services/recarga_por_aba.dart';
import '../utils/configuracao_geral_campos.dart';
import '../widgets/esqueleto.dart';
import 'editar_configuracao_geral_screen.dart';

class ConfiguracaoGeralScreen extends StatefulWidget {
  const ConfiguracaoGeralScreen({super.key});

  @override
  State<ConfiguracaoGeralScreen> createState() =>
      _ConfiguracaoGeralScreenState();
}

class _ConfiguracaoGeralScreenState extends State<ConfiguracaoGeralScreen>
    with RecargaAoFicarVisivel<ConfiguracaoGeralScreen> {
  List<ConfiguracaoGeral> _configuracoes = [];
  bool _carregando = true;
  Object? _erro;

  /// Última ficha copiada nesta sessão. Enquanto existir, aparece o botão de colar.
  List<CampoConfiguracaoGeral>? _fichaCopiada;

  @override
  int get indiceAba => 6;

  @override
  Future<void> recarregar() => _carregar();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final configuracoes = await DbService.instance.getConfiguracoesGerais();

      if (!mounted) return;
      setState(() {
        _configuracoes = configuracoes;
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

  Future<void> _criar() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const EditarConfiguracaoGeralScreen()),
    );
    if (salvou == true && mounted) await _carregar();
  }

  Future<void> _colar() async {
    final campos = _fichaCopiada;
    if (campos == null) return;
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditarConfiguracaoGeralScreen(camposIniciais: campos),
      ),
    );
    if (salvou == true && mounted) await _carregar();
  }

  Future<void> _editar(ConfiguracaoGeral configuracao) async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            EditarConfiguracaoGeralScreen(configuracao: configuracao),
      ),
    );
    if (salvou == true && mounted) await _carregar();
  }

  Future<void> _copiar(ConfiguracaoGeral configuracao) async {
    final identificacao = identificacaoConfiguracaoGeral(configuracao.campos);
    await Clipboard.setData(
      ClipboardData(text: textoExibicaoConfiguracaoGeral(configuracao.campos)),
    );
    if (!mounted) return;
    setState(() => _fichaCopiada = List.unmodifiable(configuracao.campos));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          identificacao == null
              ? 'Ficha copiada.'
              : 'Ficha $identificacao copiada.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
              Text('Não foi possível carregar as configurações: $_erro'),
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
    if (_configuracoes.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.description_rounded,
                size: 56,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                'Nenhuma configuração criada',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Crie uma ficha para cada modelo, com o resfriamento, a '
                'temperatura do bico, as zonas e o que mais precisar.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _criar,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Criar configuração'),
              ),
            ],
          ),
        ),
      );
    }

    final identificacaoCopiada = _fichaCopiada == null
        ? null
        : identificacaoConfiguracaoGeral(_fichaCopiada!);

    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Configuração geral',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${_configuracoes.length} ficha(s)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Fichas independentes de máquina. Cada uma guarda um modelo e os '
            'parâmetros dele.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _criar,
                  icon: const Icon(Icons.add),
                  label: const Text('Nova configuração'),
                ),
              ),
              if (_fichaCopiada != null) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: identificacaoCopiada == null
                      ? 'Colar ficha copiada'
                      : 'Colar ficha $identificacaoCopiada',
                  child: FilledButton.tonalIcon(
                    onPressed: _colar,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    icon: const Icon(Icons.content_paste_rounded),
                    label: const Text('Colar'),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          for (final configuracao in _configuracoes)
            _CartaoConfiguracao(
              configuracao: configuracao,
              onTap: () => _editar(configuracao),
              onCopiar: () => _copiar(configuracao),
            ),
        ],
      ),
    );
  }
}

class _CartaoConfiguracao extends StatelessWidget {
  final ConfiguracaoGeral configuracao;
  final VoidCallback onTap;
  final VoidCallback onCopiar;

  const _CartaoConfiguracao({
    required this.configuracao,
    required this.onTap,
    required this.onCopiar,
  });

  @override
  Widget build(BuildContext context) {
    final identificacao = identificacaoConfiguracaoGeral(configuracao.campos);
    final parametros = ordenarCamposConfiguracaoGeral(
      configuracao.campos,
    ).where((campo) => !ehCampoModeloConfiguracaoGeral(campo.nome)).toList();
    final corSuave = Theme.of(context).colorScheme.onSurfaceVariant;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer,
                    child: Icon(
                      Icons.description_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          identificacao ?? 'Sem identificação',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${parametros.length} parâmetro(s)',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: corSuave),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copiar ficha',
                    onPressed: onCopiar,
                    icon: const Icon(Icons.copy_all_rounded),
                  ),
                  const Icon(Icons.edit_rounded),
                ],
              ),
              if (parametros.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Nenhum parâmetro preenchido. Toque para adicionar.',
                    style: TextStyle(color: corSuave),
                  ),
                )
              else
                for (final parametro in parametros)
                  _LinhaParametro(
                    nome: parametro.nome,
                    valor: valorExibicaoConfiguracaoGeral(parametro),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinhaParametro extends StatelessWidget {
  final String nome;
  final String valor;

  const _LinhaParametro({required this.nome, required this.valor});

  @override
  Widget build(BuildContext context) {
    final corSuave = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              nome,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: corSuave),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            valor,
            textAlign: TextAlign.right,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
