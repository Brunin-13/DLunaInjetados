import 'package:material_ui/material_ui.dart';

import '../models/funcao_membro.dart';
import '../services/dispositivo_service.dart';
import '../services/papeis_service.dart';
import '../widgets/chip_funcao.dart';

/// Aba administrativa: membros, papéis e aparelhos autorizados.
class UsuariosScreen extends StatefulWidget {
  const UsuariosScreen({super.key});

  @override
  State<UsuariosScreen> createState() => _UsuariosScreenState();
}

class _UsuariosScreenState extends State<UsuariosScreen> {
  bool _carregando = true;
  bool _admin = false;
  String? _erro;
  List<MembroFabrica> _membros = const [];
  List<DispositivoFabrica> _dispositivos = const [];
  bool _aparelhosIndisponiveis = false;
  String _meuAparelhoId = '';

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
      });
    }
    try {
      final papel = await PapeisService.atualizarDoServidor();
      if (!mounted) return;
      if (papel != PapeisService.admin) {
        setState(() {
          _admin = false;
          _carregando = false;
        });
        return;
      }

      final membros = await PapeisService.listarMembros();
      var dispositivos = const <DispositivoFabrica>[];
      var indisponiveis = false;
      var meuAparelhoId = '';
      try {
        meuAparelhoId = await DispositivoService.instance.id();
        dispositivos = await DispositivoService.instance.listar();
      } catch (_) {
        // A migration de aparelhos pode ainda não ter sido executada.
        indisponiveis = true;
      }
      if (!mounted) return;
      setState(() {
        _admin = true;
        _membros = membros;
        _dispositivos = dispositivos;
        _aparelhosIndisponiveis = indisponiveis;
        _meuAparelhoId = meuAparelhoId;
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

  Future<void> _abrirAcoes(MembroFabrica membro) async {
    final acao = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: CircleAvatar(
                  child: Text(
                    membro.nome.isEmpty ? '?' : membro.nome[0].toUpperCase(),
                  ),
                ),
                title: Text(membro.nome),
                subtitle: Text(
                  '${membro.admin ? 'Administrador' : 'Operador'}'
                  '${membro.funcaoMembro == null ? '' : ' · ${membro.funcaoMembro!.rotulo}'}',
                ),
              ),
              const Divider(height: 1),
              if (!membro.admin)
                ListTile(
                  leading: const Icon(Icons.admin_panel_settings_rounded),
                  title: const Text('Tornar administrador'),
                  subtitle: const Text(
                    'Pode gerenciar membros, aparelhos e backups.',
                  ),
                  onTap: () => Navigator.pop(context, 'admin'),
                )
              else
                ListTile(
                  leading: const Icon(Icons.person_rounded),
                  title: const Text('Tornar operador'),
                  subtitle: const Text(
                    'Continua adicionando e editando, sem a área administrativa.',
                  ),
                  onTap: () => Navigator.pop(context, 'operador'),
                ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.sell_outlined,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Tag do membro',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              for (final funcao in FuncaoMembro.values)
                ListTile(
                  leading: Icon(funcao.icone, color: funcao.cor),
                  title: Text(funcao.rotulo),
                  trailing: membro.funcao == funcao.id
                      ? Icon(
                          Icons.check_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.pop(context, 'funcao:${funcao.id}'),
                ),
              if (membro.funcao != null)
                ListTile(
                  leading: const Icon(Icons.label_off_outlined),
                  title: const Text('Remover tag'),
                  onTap: () => Navigator.pop(context, 'funcao:'),
                ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.person_remove_rounded),
                title: const Text('Remover da fábrica'),
                subtitle: const Text(
                  'A conta perde o acesso. Os dados que ela criou continuam.',
                ),
                onTap: () => Navigator.pop(context, 'remover'),
              ),
            ],
          ),
        ),
      ),
    );
    if (acao == null || !mounted) return;

    if (acao.startsWith('funcao:')) {
      final id = acao.substring('funcao:'.length);
      setState(() => _carregando = true);
      try {
        await PapeisService.alterarFuncao(
          membro.userId,
          id.isEmpty ? null : id,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              id.isEmpty
                  ? 'Tag removida.'
                  : 'Tag atualizada para '
                        '${FuncaoMembro.porId(id)?.rotulo ?? id}.',
            ),
          ),
        );
        await _carregar();
      } catch (erro) {
        if (!mounted) return;
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível alterar a tag: $erro')),
        );
      }
      return;
    }

    if (acao == 'remover') {
      final confirmar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remover membro'),
          content: Text(
            '${membro.nome} deixará de acessar a fábrica. '
            'Os registros já criados por essa conta continuam no banco.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Remover'),
            ),
          ],
        ),
      );
      if (confirmar != true || !mounted) return;
    }

    setState(() => _carregando = true);
    try {
      if (acao == 'remover') {
        await PapeisService.removerMembro(membro.userId);
      } else {
        await PapeisService.alterarPapel(membro.userId, acao);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            acao == 'remover'
                ? 'Membro removido.'
                : 'Papel atualizado para '
                      '${acao == PapeisService.admin ? 'administrador' : 'operador'}.',
          ),
        ),
      );
      await _carregar();
    } catch (erro) {
      if (!mounted) return;
      setState(() => _carregando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível alterar: $erro')),
      );
    }
  }

  Future<void> _revogar(DispositivoFabrica aparelho) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revogar aparelho'),
        content: Text(
          '${aparelho.nome} perde o acesso na hora: a sessão é encerrada no '
          'servidor e o aparelho deixa de ler e gravar, mesmo com o aplicativo '
          'aberto. A pessoa pode entrar de outro aparelho autorizado.\n\n'
          'Use quando o celular foi perdido, trocado ou emprestado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revogar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    try {
      await DispositivoService.instance.revogar(aparelho.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Aparelho revogado.')));
      await _carregar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível revogar: $erro')),
      );
    }
  }

  Future<void> _autorizar(DispositivoFabrica aparelho) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Autorizar de novo'),
        content: Text(
          '${aparelho.nome} volta a poder entrar na fábrica com esta conta '
          'depois de um novo login. A sessão antiga já foi encerrada; a pessoa '
          'precisa entrar de novo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Autorizar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    try {
      await DispositivoService.instance.autorizar(aparelho.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Aparelho autorizado de novo.')),
      );
      await _carregar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível autorizar: $erro')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuários e aparelhos'),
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
    if (_carregando) return const Center(child: CircularProgressIndicator());
    if (!_admin) return _semPermissao();
    final cores = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          if (_erro != null)
            Card(
              color: cores.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Alguns dados não carregaram: $_erro',
                  style: TextStyle(color: cores.onErrorContainer),
                ),
              ),
            ),
          Text(
            'Membros',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'A tag identifica a função na fábrica (Chefe, Misturador ou '
            'Auxiliar) e aparece no Meu Perfil de cada pessoa.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          for (final membro in _membros)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: cores.primaryContainer,
                  child: Text(
                    membro.nome.isEmpty ? '?' : membro.nome[0].toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: cores.onPrimaryContainer,
                    ),
                  ),
                ),
                title: Text(membro.nome),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(membro.admin ? 'Administrador' : 'Operador'),
                      if (membro.funcaoMembro != null)
                        ChipFuncao(
                          funcao: membro.funcaoMembro!,
                          compacto: true,
                        ),
                    ],
                  ),
                ),
                trailing: Chip(
                  avatar: Icon(
                    membro.admin
                        ? Icons.admin_panel_settings_rounded
                        : Icons.badge_outlined,
                    size: 18,
                  ),
                  label: Text(membro.admin ? 'Admin' : 'Operador'),
                  visualDensity: VisualDensity.compact,
                ),
                onTap: () => _abrirAcoes(membro),
              ),
            ),
          const SizedBox(height: 18),
          Text(
            'Aparelhos',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Cada celular ou computador que abriu a fábrica aparece aqui. '
            'Revogar encerra a sessão do aparelho no servidor: ele não lê nem '
            'grava mais, mesmo com o aplicativo aberto.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          if (_aparelhosIndisponiveis)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline_rounded),
                title: Text('Lista de aparelhos indisponível'),
                subtitle: Text(
                  'Execute a migration 20261215_dispositivos.sql no Supabase '
                  'para ativar a revogação por aparelho.',
                ),
              ),
            )
          else if (_dispositivos.isEmpty)
            const Card(
              child: ListTile(
                leading: Icon(Icons.devices_other_rounded),
                title: Text('Nenhum aparelho registrado'),
                subtitle: Text(
                  'Os aparelhos aparecem depois que cada conta entrar na '
                  'fábrica com esta versão do app.',
                ),
              ),
            )
          else
            for (final aparelho in _dispositivos)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    aparelho.revogado
                        ? Icons.phonelink_erase_rounded
                        : Icons.smartphone_rounded,
                    color: aparelho.revogado ? cores.error : cores.primary,
                  ),
                  title: Text(aparelho.nome),
                  subtitle: Text(
                    '${_nomeMembro(aparelho.userId)} · '
                    '${aparelho.modelo.isEmpty ? aparelho.plataforma : aparelho.modelo}\n'
                    '${aparelho.revogado ? 'Revogado' : 'Visto'} '
                    '${_dataHora(aparelho.vistoEm)}',
                  ),
                  isThreeLine: true,
                  trailing: aparelho.revogado
                      ? TextButton.icon(
                          onPressed: () => _autorizar(aparelho),
                          icon: const Icon(Icons.lock_open_rounded, size: 18),
                          label: const Text('Autorizar'),
                        )
                      : aparelho.id == _meuAparelhoId
                      ? const Chip(
                          label: Text('Este aparelho'),
                          visualDensity: VisualDensity.compact,
                        )
                      : TextButton(
                          onPressed: () => _revogar(aparelho),
                          child: const Text('Revogar'),
                        ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _semPermissao() {
    final cores = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline_rounded, size: 52, color: cores.primary),
            const SizedBox(height: 14),
            Text(
              'Área do administrador',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Só o administrador da fábrica pode gerenciar membros, papéis '
              'e aparelhos. Peça a ele para liberar o acesso.',
              textAlign: TextAlign.center,
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  String _nomeMembro(String userId) {
    for (final membro in _membros) {
      if (membro.userId == userId) return membro.nome;
    }
    return 'Conta sem nome';
  }

  String _dataHora(DateTime? data) {
    if (data == null) return 'em data desconhecida';
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final hora = data.hour.toString().padLeft(2, '0');
    final minuto = data.minute.toString().padLeft(2, '0');
    return 'em $dia/$mes/${data.year} $hora:$minuto';
  }
}
