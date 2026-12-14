import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/log_admin_service.dart';

/// Trilha de ações administrativas gravada no servidor.
///
/// A tabela `log_admin` é escrita só por gatilho: troca de papel, remoção de
/// membro, revogação e autorização de aparelho. O aplicativo só lê.
class LogAdminScreen extends StatefulWidget {
  const LogAdminScreen({super.key});

  @override
  State<LogAdminScreen> createState() => _LogAdminScreenState();
}

class _LogAdminScreenState extends State<LogAdminScreen> {
  List<AcaoAdmin> _acoes = const [];
  bool _carregando = true;
  bool _migrationPendente = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    if (mounted) {
      setState(() {
        _carregando = true;
        _erro = null;
        _migrationPendente = false;
      });
    }
    try {
      final acoes = await LogAdminService.instance.listar();
      if (!mounted) return;
      setState(() {
        _acoes = acoes;
        _carregando = false;
      });
    } on PostgrestException catch (erro) {
      if (!mounted) return;
      final texto = erro.message.toLowerCase();
      final ausente =
          erro.code == 'PGRST205' ||
          erro.code == '42P01' ||
          texto.contains('could not find the table') ||
          texto.contains('does not exist');
      setState(() {
        _migrationPendente = ausente;
        _erro = ausente ? null : erro.message;
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erro = '$erro';
        _carregando = false;
      });
    }
  }

  IconData _icone(AcaoAdmin acao) {
    switch (acao.acao) {
      case 'papel_alterado':
        return Icons.manage_accounts_rounded;
      case 'membro_removido':
        return Icons.person_remove_rounded;
      case 'aparelho_revogado':
        return Icons.phonelink_erase_rounded;
      case 'aparelho_autorizado':
        return Icons.lock_open_rounded;
      default:
        return Icons.history_rounded;
    }
  }

  String _data(DateTime data) => DateFormat('dd/MM/yyyy HH:mm').format(data);

  String _quem(AcaoAdmin acao) {
    final autor = acao.autorNome.isNotEmpty
        ? acao.autorNome
        : (acao.autorId.isEmpty ? 'Sistema' : 'Conta removida');
    final alvo = acao.alvoNome.isNotEmpty
        ? acao.alvoNome
        : (acao.alvoId.isEmpty ? '' : 'conta removida');
    return alvo.isEmpty ? autor : '$autor → $alvo';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Registro de ações'),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _conteudo(),
    );
  }

  Widget _conteudo() {
    final cores = Theme.of(context).colorScheme;
    if (_carregando) return const Center(child: CircularProgressIndicator());

    if (_migrationPendente) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.storage_rounded, size: 44, color: cores.primary),
              const SizedBox(height: 12),
              const Text(
                'Registro ainda não configurado',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Execute a migration 20261216_log_admin.sql no Supabase para '
                'começar a registrar as ações de administração.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _carregar,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tentar de novo'),
              ),
            ],
          ),
        ),
      );
    }

    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 44, color: cores.error),
              const SizedBox(height: 12),
              const Text(
                'Não foi possível ler o registro',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                _erro!,
                textAlign: TextAlign.center,
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _carregar,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tentar de novo'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.verified_user_rounded, color: cores.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Estas ações são gravadas pelo banco e não podem ser '
                      'editadas nem apagadas pelo aplicativo.',
                      style: TextStyle(color: cores.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_acoes.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(Icons.history_rounded, size: 40, color: cores.primary),
                    const SizedBox(height: 10),
                    const Text(
                      'Nenhuma ação registrada',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Trocar papel, remover membro, revogar ou autorizar um '
                      'aparelho aparece aqui.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cores.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final acao in _acoes)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: cores.primaryContainer,
                    child: Icon(
                      _icone(acao),
                      color: cores.onPrimaryContainer,
                      size: 20,
                    ),
                  ),
                  title: Text(acao.titulo),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_quem(acao)),
                      if (acao.detalhe.isNotEmpty) Text(acao.detalhe),
                      Text(
                        _data(acao.quando),
                        style: TextStyle(color: cores.onSurfaceVariant),
                      ),
                    ],
                  ),
                  isThreeLine: true,
                ),
              ),
        ],
      ),
    );
  }
}
