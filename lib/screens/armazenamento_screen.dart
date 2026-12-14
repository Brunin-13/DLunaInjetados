import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/cache_local_service.dart';
import '../services/diagnostico_armazenamento.dart';
import '../services/retencao_service.dart';
import '../utils/formato_bytes.dart';
import 'backup_screen.dart';

/// Mede o espaço usado, mostra as tabelas e permite ajustar os prazos.
class ArmazenamentoScreen extends StatefulWidget {
  const ArmazenamentoScreen({super.key});

  @override
  State<ArmazenamentoScreen> createState() => _ArmazenamentoScreenState();
}

class _ArmazenamentoScreenState extends State<ArmazenamentoScreen> {
  late Future<DiagnosticoArmazenamento> _diagnostico;
  final _historico = TextEditingController();
  final _mural = TextEditingController();
  final _excluidos = TextEditingController();
  bool _salvandoPrazos = false;
  bool _aplicando = false;
  bool _limpandoCache = false;

  @override
  void initState() {
    super.initState();
    _diagnostico = DiagnosticoArmazenamentoService.instance.medir();
    _carregarPrazos();
  }

  @override
  void dispose() {
    _historico.dispose();
    _mural.dispose();
    _excluidos.dispose();
    super.dispose();
  }

  Future<void> _carregarPrazos() async {
    final retencao = RetencaoService.instance;
    final valores = await Future.wait([
      retencao.diasHistorico(),
      retencao.diasMural(),
      retencao.diasExcluidos(),
    ]);
    if (!mounted) return;
    setState(() {
      _historico.text = '${valores[0]}';
      _mural.text = '${valores[1]}';
      _excluidos.text = '${valores[2]}';
    });
  }

  void _recarregar() {
    setState(() {
      _diagnostico = DiagnosticoArmazenamentoService.instance.medir();
    });
  }

  Future<void> _salvarPrazos() async {
    setState(() => _salvandoPrazos = true);
    try {
      final retencao = RetencaoService.instance;
      await retencao.salvarDias(
        RetencaoService.chaveHistorico,
        int.tryParse(_historico.text) ?? RetencaoService.padraoHistorico,
      );
      await retencao.salvarDias(
        RetencaoService.chaveMural,
        int.tryParse(_mural.text) ?? RetencaoService.padraoMural,
      );
      await retencao.salvarDias(
        RetencaoService.chaveExcluidos,
        int.tryParse(_excluidos.text) ?? RetencaoService.padraoExcluidos,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Prazos de retenção salvos.')),
      );
      await _carregarPrazos();
      _recarregar();
    } finally {
      if (mounted) setState(() => _salvandoPrazos = false);
    }
  }

  Future<void> _aplicarRetencao() async {
    setState(() => _aplicando = true);
    try {
      final resultado = await RetencaoService.instance.aplicar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            resultado.total == 0
                ? 'Nada para limpar dentro dos prazos atuais.'
                : '${resultado.total} registro(s) antigo(s) removido(s) do aparelho.'
                      '${resultado.compactado ? ' Banco compactado.' : ''}',
          ),
        ),
      );
      _recarregar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Não foi possível limpar: $erro')));
    } finally {
      if (mounted) setState(() => _aplicando = false);
    }
  }

  Future<void> _limparCache() async {
    setState(() => _limpandoCache = true);
    try {
      final removidos = await CacheLocalService.instance.limparAntigos(
        idade: Duration.zero,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removidos.arquivos == 0
                ? 'Nenhum arquivo temporário do app para limpar.'
                : '${removidos.arquivos} arquivo(s) removido(s) '
                      '(${formatarBytes(removidos.bytes)}).',
          ),
        ),
      );
      _recarregar();
    } finally {
      if (mounted) setState(() => _limpandoCache = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Armazenamento')),
      body: FutureBuilder<DiagnosticoArmazenamento>(
        future: _diagnostico,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErroArmazenamento(
              mensagem: '${snapshot.error}',
              onTentar: _recarregar,
            );
          }
          final dados = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async => _recarregar(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                _cartaoResumo(dados),
                const SizedBox(height: 12),
                _cartaoDetalhes(dados),
                const SizedBox(height: 12),
                _cartaoRetencao(),
                const SizedBox(height: 12),
                _cartaoTemporarios(dados),
                const SizedBox(height: 12),
                _cartaoBackups(dados),
                const SizedBox(height: 12),
                _cartaoTabelas(dados),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _cartaoResumo(DiagnosticoArmazenamento dados) {
    final cores = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.storage_rounded, color: cores.primary),
                const SizedBox(width: 10),
                Text(
                  formatarBytes(dados.totalBytes),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${dados.totalLinhas} registros no aparelho · '
              '${dados.totalPendentes} aguardando sincronizar',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Medido em ${_dataHora(dados.atualizadoEm)}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoDetalhes(DiagnosticoArmazenamento dados) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            _linha('Banco de dados', formatarBytes(dados.bancoBytes)),
            _linha('Arquivo WAL', formatarBytes(dados.walBytes)),
            _linha('Backups automáticos', formatarBytes(dados.backupsDiariosBytes)),
            _linha('Cópia de atualização', formatarBytes(dados.backupAtualizacaoBytes)),
            _linha(
              'Espaço livre no banco',
              formatarBytes(dados.espacoLivreBytes),
            ),
            if (dados.ultimaCompactacao != null)
              _linha(
                'Última compactação',
                _dataHora(dados.ultimaCompactacao!),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoRetencao() {
    final cores = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Prazos de retenção',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Nada com alteração pendente é apagado. O histórico antigo '
              'continua na nuvem e pode ser consultado com internet.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            _campoDias(
              'Histórico no aparelho',
              _historico,
              'dias',
            ),
            const SizedBox(height: 10),
            _campoDias('Anotações (mural)', _mural, 'dias'),
            const SizedBox(height: 10),
            _campoDias('Registros excluídos', _excluidos, 'dias'),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _salvandoPrazos ? null : _salvarPrazos,
                    icon: const Icon(Icons.save_rounded),
                    label: Text(_salvandoPrazos ? 'Salvando...' : 'Salvar prazos'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _aplicando ? null : _aplicarRetencao,
                    icon: _aplicando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cleaning_services_rounded),
                    label: Text(_aplicando ? 'Limpando...' : 'Aplicar agora'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoTemporarios(DiagnosticoArmazenamento dados) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.photo_camera_back_rounded),
        title: const Text('Fotos e arquivos temporários'),
        subtitle: Text(
          '${dados.cacheArquivos} arquivo(s) · ${formatarBytes(dados.cacheBytes)}\n'
          'Os temporários com mais de 24 h são limpos ao abrir o app.',
        ),
        isThreeLine: true,
        trailing: TextButton(
          onPressed: _limpandoCache ? null : _limparCache,
          child: Text(_limpandoCache ? 'Limpando...' : 'Limpar'),
        ),
      ),
    );
  }

  Widget _cartaoBackups(DiagnosticoArmazenamento dados) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.backup_rounded),
        title: const Text('Backups do aparelho'),
        subtitle: Text(
          '${dados.backups.length} cópia(s) · '
          '${formatarBytes(dados.backupsDiariosBytes)}\n'
          'Um backup automático é feito por dia ao abrir o app.',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          await Navigator.push<void>(
            context,
            MaterialPageRoute(builder: (_) => const BackupScreen()),
          );
          if (mounted) _recarregar();
        },
      ),
    );
  }

  Widget _cartaoTabelas(DiagnosticoArmazenamento dados) {
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.table_chart_rounded),
        title: const Text('Tabelas do banco'),
        subtitle: Text('${dados.tabelas.length} tabelas medidas'),
        children: [
          for (final tabela in dados.tabelas)
            ListTile(
              dense: true,
              title: Text(tabela.nome),
              subtitle: Text(
                '${tabela.linhas} registro(s) · '
                '${tabela.pendentes} pendente(s) · '
                '${tabela.excluidos} excluído(s)',
              ),
              trailing: Text(formatarBytes(tabela.bytes ?? 0)),
            ),
        ],
      ),
    );
  }

  Widget _campoDias(String rotulo, TextEditingController controller, String sufixo) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: rotulo,
        suffixText: sufixo,
        helperText: 'Entre 1 e 3650 dias',
      ),
    );
  }

  Widget _linha(String rotulo, String valor) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              rotulo,
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
          ),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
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

class _ErroArmazenamento extends StatelessWidget {
  const _ErroArmazenamento({required this.mensagem, required this.onTentar});

  final String mensagem;
  final VoidCallback onTentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.storage_rounded, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Não foi possível medir o armazenamento.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(mensagem, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onTentar, child: const Text('Tentar de novo')),
          ],
        ),
      ),
    );
  }
}
