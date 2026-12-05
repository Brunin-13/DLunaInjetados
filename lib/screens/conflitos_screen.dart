import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import '../services/sync_service.dart';
import '../services/db_service.dart';
import '../widgets/esqueleto.dart';

class ConflitosScreen extends StatefulWidget {
  const ConflitosScreen({super.key});

  @override
  State<ConflitosScreen> createState() => _ConflitosScreenState();
}

class _ConflitosScreenState extends State<ConflitosScreen> {
  List<Map<String, dynamic>> _conflitos = [];
  bool _carregando = true;
  bool _resolvendoTudo = false;
  Object? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final db = await DbService.instance.database;
      final maps = await db.query(
        'conflitos',
        where: 'deletado_em IS NULL',
        orderBy: 'criado_em DESC',
      );
      if (mounted) {
        setState(() {
          _conflitos = maps;
          _carregando = false;
          _erro = null;
        });
      }
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = erro;
      });
    }
  }

  Future<void> _resolver(String conflitoId, String acao) async {
    try {
      await SyncService.instance.resolverConflito(conflitoId, acao);
      await _carregar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível resolver o conflito: $erro')),
      );
    }
  }

  Future<void> _limparTodos() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Limpar todos os avisos?'),
        content: Text(
          'Isto fecha os ${_conflitos.length} avisos da lista. '
          'Nenhum dado do aparelho ou da nuvem será apagado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Limpar avisos'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _resolvendoTudo = true);
    try {
      final removidos = await SyncService.instance.limparTodosConflitos();
      await _carregar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removidos == 1
                ? '1 aviso removido da lista.'
                : '$removidos avisos removidos da lista.',
          ),
        ),
      );
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível limpar os avisos: $erro')),
      );
    } finally {
      if (mounted) setState(() => _resolvendoTudo = false);
    }
  }

  String _nomeTabela(String tabela) {
    switch (tabela) {
      case 'injetoras':
        return 'Injetora';
      case 'modelos_sapato':
        return 'Modelo';
      case 'dosagens':
        return 'Dosagem';
      case 'parametros':
        return 'Parâmetros';
      case 'injetora_modelos':
        return 'Vínculo máquina/modelo';
      case 'matriz_qualidade':
        return 'Matriz de qualidade';
      case 'matrizes':
        return 'Matriz';
      case 'aquecimentos_modelo':
        return 'Aquecimento';
      case 'configuracoes_injecao':
        return 'Configuração de injeção';
      case 'configuracao_geral':
        return 'Configuração geral';
      case 'materiais':
        return 'Material';
      case 'historico':
        return 'Histórico';
      case 'observacoes':
        return 'Observação';
      default:
        return tabela;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Scaffold(body: EsqueletoLista());
    }

    if (_erro != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Conflitos de sincronização')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.sync_problem,
                  size: 56,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  'Não foi possível carregar os avisos de conflito.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    setState(() {
                      _carregando = true;
                      _erro = null;
                    });
                    _carregar();
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar de novo'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_conflitos.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Conflitos de sincronização')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.sync,
                size: 56,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 16),
              Text(
                'Sem conflitos pendentes',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Conflitos de sincronização')),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _conflitos.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) return _cabecalho();
          final c = _conflitos[index - 1];
          final tabela = _nomeTabela(c['tabela'] as String);
          final registroId = c['registro_id'] as String;
          final valorLocal = c['valor_local'] as String?;
          final valorNuvem = c['valor_nuvem'] as String?;

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Chip(
                        label: Text(tabela),
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.tertiaryContainer,
                        labelStyle: TextStyle(
                          color: Theme.of(
                            context,
                          ).colorScheme.onTertiaryContainer,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'ID: $registroId',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (valorLocal != null)
                    _versaoCard(
                      context,
                      'Versão local',
                      valorLocal,
                      Theme.of(context).colorScheme.primary,
                    ),
                  if (valorNuvem != null)
                    _versaoCard(
                      context,
                      'Versão na nuvem',
                      valorNuvem,
                      Theme.of(context).colorScheme.secondary,
                    ),
                  const SizedBox(height: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (valorLocal != null)
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              _resolver(c['id'] as String, 'manter_local'),
                          icon: const Icon(Icons.device_unknown, size: 18),
                          label: const Text('Manter local'),
                        ),
                      if (valorNuvem != null)
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              _resolver(c['id'] as String, 'manter_nuvem'),
                          icon: const Icon(Icons.cloud, size: 18),
                          label: const Text('Manter nuvem'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _resolver(c['id'] as String, 'ignorar'),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Ignorar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _cabecalho() {
    final cores = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: cores.tertiaryContainer.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cores.tertiary.withValues(alpha: 0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sync_problem, color: cores.onTertiaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_conflitos.length} aviso(s) pendente(s)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cores.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Avisos antigos podem continuar aqui mesmo depois que os '
              'registros foram apagados. Limpar a lista não altera nenhum '
              'dado do aparelho ou da nuvem.',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _resolvendoTudo ? null : _limparTodos,
                icon: _resolvendoTudo
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cleaning_services_outlined),
                label: Text(
                  _resolvendoTudo ? 'Limpando...' : 'Limpar todos os avisos',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _versaoCard(
    BuildContext context,
    String titulo,
    String json,
    Color cor,
  ) {
    Map<String, dynamic> dados;
    try {
      dados = jsonDecode(json);
    } catch (_) {
      dados = {'_erro': 'Não foi possível decodificar'};
    }

    final linhas = <Widget>[];
    dados.forEach((chave, valor) {
      if (chave == 'sincronizado' || chave == 'deletado_em') return;
      linhas.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            '$chave: $valor',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      );
    });

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: cor.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: cor.withValues(alpha: 0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: cor,
              ),
            ),
            const SizedBox(height: 6),
            ...linhas,
          ],
        ),
      ),
    );
  }
}
