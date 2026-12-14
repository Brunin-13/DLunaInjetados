import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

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
