import 'package:material_ui/material_ui.dart';

import '../services/backup_service.dart';
import '../services/diagnostico_armazenamento.dart';
import '../services/sync_service.dart';
import '../utils/formato_bytes.dart';

/// Backup diário do banco local e restauração testada.
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  late Future<List<BackupArquivo>> _backups;
  bool _executando = false;
  String? _mensagemTeste;
  bool _testeOk = false;

  @override
  void initState() {
    super.initState();
    _backups = BackupService.instance.listar();
  }

  void _recarregar() {
    setState(() {
      _backups = BackupService.instance.listar();
    });
  }

  Future<void> _fazerBackup() async {
    setState(() => _executando = true);
    try {
      final resultado = await BackupService.instance.backupDiario(forcar: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            resultado == null
                ? 'Não foi possível criar o backup agora.'
                : 'Backup criado (${formatarBytes(resultado.bytes)}).',
          ),
        ),
      );
      _recarregar();
    } finally {
      if (mounted) setState(() => _executando = false);
    }
  }

  Future<void> _testarRestauracao([BackupArquivo? arquivo]) async {
    setState(() {
      _executando = true;
      _mensagemTeste = null;
    });
    try {
      final resultado = await BackupService.instance.testarRestauracao(arquivo);
      if (!mounted) return;
      setState(() {
        _testeOk = resultado.ok;
        _mensagemTeste = resultado.ok
            ? 'Teste concluído: ${resultado.tabelas} tabelas legíveis e '
                  '${resultado.registros} registro(s) de amostra.'
            : resultado.mensagem ?? 'O backup não passou no teste.';
      });
    } finally {
      if (mounted) setState(() => _executando = false);
    }
  }

  Future<void> _restaurar(BackupArquivo arquivo) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restaurar backup'),
        content: Text(
          'O banco do aparelho será substituído pelo backup de '
          '${_dataHora(arquivo.modificadoEm)}.\n\n'
          'Antes da troca, o app guarda uma cópia do estado atual em '
          '"antes_restauracao.db". Sincronize os outros aparelhos depois.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _executando = true);
    try {
      await BackupService.instance.restaurar(arquivo);
      SyncService.revisaoDados.value++;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Backup restaurado. Feche e abra o app para recarregar as telas.',
          ),
        ),
      );
      _recarregar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Falha ao restaurar: $erro')));
    } finally {
      if (mounted) setState(() => _executando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Backup e restauração')),
      body: RefreshIndicator(
        onRefresh: () async => _recarregar(),
        child: FutureBuilder<List<BackupArquivo>>(
          future: _backups,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final backups = snapshot.data ?? const <BackupArquivo>[];
            final ultimo = backups.isEmpty ? null : backups.first;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.backup_rounded, color: cores.primary),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Backup do aparelho',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Um backup compactado é criado automaticamente uma '
                          'vez por dia, ao abrir o aplicativo. Ficam os 7 mais '
                          'recentes, sempre com a restauração testada.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: cores.onSurfaceVariant),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          ultimo == null
                              ? 'Nenhum backup criado ainda.'
                              : 'Último: ${_dataHora(ultimo.modificadoEm)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cores.onSurfaceVariant),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _executando ? null : _fazerBackup,
                                icon: const Icon(Icons.save_rounded),
                                label: Text(
                                  _executando ? 'Aguarde...' : 'Fazer agora',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _executando || ultimo == null
                                    ? null
                                    : () => _testarRestauracao(ultimo),
                                icon: const Icon(Icons.verified_rounded),
                                label: const Text('Testar'),
                              ),
                            ),
                          ],
                        ),
                        if (_mensagemTeste != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _testeOk
                                  ? cores.primaryContainer
                                  : cores.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _mensagemTeste!,
                              style: TextStyle(
                                color: _testeOk
                                    ? cores.onPrimaryContainer
                                    : cores.onErrorContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Cópias guardadas',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (snapshot.hasError)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.error_outline_rounded),
                      title: const Text('Não foi possível listar os backups'),
                      subtitle: Text('${snapshot.error}'),
                    ),
                  )
                else if (backups.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.inbox_rounded),
                      title: Text('Nenhum backup no aparelho'),
                      subtitle: Text(
                        'Toque em "Fazer agora" para criar a primeira cópia.',
                      ),
                    ),
                  )
                else
                  for (final arquivo in backups)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.archive_rounded),
                        title: Text(_dataHora(arquivo.modificadoEm)),
                        subtitle: Text(
                          '${formatarBytes(arquivo.bytes)} · ${arquivo.nome}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: PopupMenuButton<String>(
                          enabled: !_executando,
                          onSelected: (acao) {
                            if (acao == 'testar') _testarRestauracao(arquivo);
                            if (acao == 'restaurar') _restaurar(arquivo);
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'testar',
                              child: Text('Testar esta cópia'),
                            ),
                            PopupMenuItem(
                              value: 'restaurar',
                              child: Text('Restaurar esta cópia'),
                            ),
                          ],
                        ),
                      ),
                    ),
                const SizedBox(height: 16),
                Card(
                  color: cores.surfaceContainerHighest,
                  child: const Padding(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cópia fora do aparelho',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Este backup protege contra arquivo corrompido ou '
                          'aparelho perdido, mas fica na mesma pasta privada do '
                          'app. Para uma cópia externa, o administrador deve '
                          'usar o pg_dump do Supabase (instruções no README) e '
                          'guardar o arquivo em local seguro.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _dataHora(DateTime data) {
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final hora = data.hour.toString().padLeft(2, '0');
    final minuto = data.minute.toString().padLeft(2, '0');
    return '$dia/$mes/${data.year} $hora:$minuto';
  }
}
