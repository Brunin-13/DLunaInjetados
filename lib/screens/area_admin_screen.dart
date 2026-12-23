import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/keepalive_admin_service.dart';
import '../services/papeis_service.dart';
import 'armazenamento_screen.dart';
import 'backup_screen.dart';
import 'log_admin_screen.dart';
import 'privacidade_screen.dart';
import 'usuarios_screen.dart';

/// Central administrativa da fábrica.
///
/// Reúne membros/papéis, aparelhos, backup, armazenamento e o comando para
/// definir um administrador direto no Supabase. Quem não é administrador vê
/// apenas as instruções, sem acesso às ações.
class AreaAdminScreen extends StatefulWidget {
  const AreaAdminScreen({super.key});

  @override
  State<AreaAdminScreen> createState() => _AreaAdminScreenState();
}

class _AreaAdminScreenState extends State<AreaAdminScreen> {
  bool _carregando = true;
  bool _admin = false;
  bool _keepaliveCarregando = false;
  bool _keepalivePingando = false;
  KeepaliveStatus? _keepalive;
  String? _keepaliveErro;

  static const String _sqlAdmin = '''
UPDATE public.membros
   SET papel = 'admin'
 WHERE user_id = (
   SELECT id FROM auth.users
    WHERE email = 'email-do-admin@exemplo.com'
 );''';

  static const String _sqlListar = '''
SELECT m.user_id, p.nome, m.papel
  FROM public.membros m
  LEFT JOIN public.perfis p ON p.id = m.user_id
 ORDER BY m.criado_em;''';

  @override
  void initState() {
    super.initState();
    _carregarPapel();
  }

  Future<void> _carregarPapel() async {
    if (mounted) setState(() => _carregando = true);
    final papel = await PapeisService.atualizarDoServidor();
    if (!mounted) return;
    setState(() {
      _admin = papel == PapeisService.admin;
      _carregando = false;
    });
    if (_admin) {
      await _carregarKeepalive();
    }
  }

  Future<void> _carregarKeepalive() async {
    if (mounted) {
      setState(() {
        _keepaliveCarregando = true;
        _keepaliveErro = null;
      });
    }
    try {
      final status = await KeepaliveAdminService.instance.status();
      if (!mounted) return;
      setState(() {
        _keepalive = status;
        _keepaliveCarregando = false;
      });
    } on PostgrestException catch (erro) {
      if (!mounted) return;
      final texto = erro.message.toLowerCase();
      final ausente =
          erro.code == 'PGRST202' ||
          erro.code == '42883' ||
          erro.code == '42P01' ||
          texto.contains('could not find the function') ||
          texto.contains('does not exist');
      setState(() {
        _keepaliveCarregando = false;
        _keepaliveErro = ausente
            ? 'Migration do keepalive ainda n?o aplicada no Supabase.'
            : erro.message;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _keepaliveCarregando = false;
        _keepaliveErro = '$erro';
      });
    }
  }

  Future<void> _pingKeepalive() async {
    if (_keepalivePingando) return;
    setState(() => _keepalivePingando = true);
    try {
      final status = await KeepaliveAdminService.instance.registrarPing();
      if (!mounted) return;
      setState(() {
        _keepalive = status;
        _keepaliveErro = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Keepalive enviado ao banco.')),
      );
    } on PostgrestException catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Falha ao enviar keepalive: ${erro.message}')),
      );
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Falha ao enviar keepalive: $erro')),
      );
    } finally {
      if (mounted) setState(() => _keepalivePingando = false);
    }
  }

  Future<void> _copiar(String texto, String aviso) async {
    await Clipboard.setData(ClipboardData(text: texto));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
  }

  Future<void> _abrir(Widget tela) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => tela),
    );
    if (mounted) _carregarPapel();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Área Admin'),
        actions: [
          IconButton(
            tooltip: 'Verificar permissão',
            onPressed: _carregando ? null : _carregarPapel,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _conteudo(),
    );
  }

  Widget _conteudo() {
    final cores = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [cores.primary, cores.secondary],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.admin_panel_settings_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _admin ? 'Administrador' : 'Acesso restrito',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _admin
                          ? 'Gerencie a equipe, os aparelhos e as cópias de segurança.'
                          : 'Peça ao administrador da fábrica para liberar esta conta.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_admin) ...[
          _cardKeepalive(cores),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.manage_accounts_rounded),
              title: const Text('Usuários e aparelhos'),
              subtitle: const Text(
                'Aceitar membros, definir papéis e revogar celulares',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _abrir(const UsuariosScreen()),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.backup_rounded),
              title: const Text('Backup e restauração'),
              subtitle: const Text(
                'Cópia diária do banco, teste e restauração',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _abrir(const BackupScreen()),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.storage_rounded),
              title: const Text('Armazenamento e retenção'),
              subtitle: const Text('Prazos, cache e espaço usado no aparelho'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _abrir(const ArmazenamentoScreen()),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('Registro de ações'),
              subtitle: const Text(
                'Quem trocou papel, removeu membro ou revogou aparelho',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _abrir(const LogAdminScreen()),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Card(
          child: ListTile(
            leading: const Icon(Icons.shield_rounded),
            title: const Text('Privacidade e dados'),
            subtitle: const Text('Aviso interno, prazos e direitos da equipe'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _abrir(const PrivacidadeScreen()),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Definir administrador pelo Supabase',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'O papel de verdade fica em `membros.papel` no servidor. Se ainda '
          'não existe nenhum administrador, rode a migration '
          '20261214_papeis_admin_operador.sql: o membro mais antigo assume. '
          'Para escolher outra conta, execute no SQL Editor do Supabase:',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        _blocoSql(_sqlAdmin),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _copiar(_sqlAdmin, 'Comando copiado.'),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copiar comando'),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Para ver quem é quem antes de trocar:',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        _blocoSql(_sqlListar),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _copiar(_sqlListar, 'Consulta copiada.'),
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copiar consulta'),
          ),
        ),
        if (!_admin) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _carregarPapel,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Já fui liberado — verificar de novo'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _cardKeepalive(ColorScheme cores) {
    final status = _keepalive;
    final corStatus = switch (status?.nivel) {
      'ok' => Colors.green,
      'atencao' => Colors.orange,
      'critico' => Colors.red,
      _ => cores.outline,
    };
    final diasRestantes = status?.diasRestantes;
    final resumo = status == null
        ? 'Sem dados carregados.'
        : status.ultimoPing == null
        ? 'Nenhum ping manual registrado ainda.'
        : '?ltimo ping: ${KeepaliveAdminService.instance.formatarData(status.ultimoPing)}';
    final detalhe = status == null
        ? 'Toque em atualizar para ver o status do banco.'
        : status.ultimoPing == null
        ? 'O keepalive autom?tico do GitHub continua ativo. Use o bot?o para registrar atividade manual.'
        : 'Faltam cerca de ${diasRestantes ?? '?'} dia(s) para a janela de 7 dias de inatividade. Total de pings manuais: ${status.total}.';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.cloud_done_rounded, color: corStatus),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Status do banco (keepalive)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Atualizar status',
                  onPressed: _keepaliveCarregando ? null : _carregarKeepalive,
                  icon: _keepaliveCarregando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: corStatus.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: corStatus.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    status?.rotulo ?? 'Carregando',
                    style: TextStyle(
                      color: corStatus,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  resumo,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cores.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _keepaliveErro ?? detalhe,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: _keepaliveErro != null
                    ? Colors.red
                    : cores.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: (_keepalivePingando || _keepaliveCarregando)
                    ? null
                    : _pingKeepalive,
                icon: _keepalivePingando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.bolt_rounded),
                label: Text(
                  _keepalivePingando ? 'Enviando...' : 'Enviar keepalive agora',
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Cria um registro simples no banco (sem dados sens?veis) s? para registrar atividade.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _blocoSql(String texto) {
    final cores = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cores.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cores.outlineVariant),
      ),
      child: SelectableText(
        texto,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12.5,
          height: 1.45,
        ),
      ),
    );
  }
}
