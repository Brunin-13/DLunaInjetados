import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/funcao_membro.dart';
import '../services/db_service.dart';
import '../services/papeis_service.dart';
import '../services/perfil_service.dart';
import '../widgets/chip_funcao.dart';

/// Perfil da conta logada: mostra o e-mail de acesso e permite ajustar o nome
/// que aparece nas anotações, votos e registros.
class MeuPerfilScreen extends StatefulWidget {
  const MeuPerfilScreen({super.key});

  @override
  State<MeuPerfilScreen> createState() => _MeuPerfilScreenState();
}

class _MeuPerfilScreenState extends State<MeuPerfilScreen> {
  final _nomeController = TextEditingController();
  String? _email;
  String _papel = PapeisService.operador;
  String? _funcao;
  String _nomeOriginal = '';
  bool _pendente = false;
  bool _carregando = true;
  bool _salvando = false;
  bool _enviandoPendente = false;
  bool _alterou = false;

  bool get _podeSalvar {
    final nome = _nomeController.text.trim();
    return !_salvando && nome.isNotEmpty && nome != _nomeOriginal;
  }

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _nomeController.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final nome = await DbService.instance.getNomeUsuario() ?? '';
    String? email;
    try {
      email = Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      // Sem sessão/Supabase: mostra o que houver no aparelho.
    }
    final pendente = await PerfilService.temPendente();
    try {
      await PapeisService.atualizarDoServidor();
    } catch (_) {
      // Sem rede: usa a cópia local confirmada para esta conta.
    }
    final papel = await PapeisService.papel();
    final funcao = await PapeisService.funcao();
    if (!mounted) return;
    setState(() {
      _nomeController.text = nome;
      _nomeOriginal = nome;
      _email = email;
      _pendente = pendente;
      _papel = papel;
      _funcao = funcao;
      _carregando = false;
    });
  }

  Future<void> _salvar() async {
    final nome = _nomeController.text.trim();
    if (nome.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe seu nome antes de salvar.')),
      );
      return;
    }
    if (!_podeSalvar) return;

    setState(() => _salvando = true);
    try {
      await DbService.instance.salvarNomeUsuario(nome);
      final enviou = await PerfilService.salvarNome(nome);
      if (!mounted) return;
      setState(() {
        _nomeOriginal = nome;
        _pendente = !enviou;
        _alterou = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enviou
                ? 'Nome salvo na sua conta.'
                : 'Nome salvo no aparelho. Ele será enviado quando houver '
                      'conexão.',
          ),
        ),
      );
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível salvar o nome: $erro')),
      );
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _enviarPendente() async {
    if (_enviandoPendente) return;
    setState(() => _enviandoPendente = true);
    final enviou = await PerfilService.enviarPendente();
    if (!mounted) return;
    setState(() {
      _pendente = !enviou;
      _enviandoPendente = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enviou
              ? 'Nome enviado para a nuvem.'
              : 'Ainda sem conexão. O nome continua salvo no aparelho.',
        ),
      ),
    );
  }

  Future<void> _voltar() async {
    if (_salvando) return;
    final nome = _nomeController.text.trim();
    if (!_salvando && nome != _nomeOriginal) {
      final descartar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Descartar alterações?'),
          content: const Text(
            'O nome novo ainda não foi salvo. Se voltar agora, ele será '
            'descartado.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Continuar editando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Descartar'),
            ),
          ],
        ),
      );
      if (descartar != true || !mounted) return;
    }
    if (mounted) Navigator.of(context).pop(_alterou);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_voltar());
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Meu Perfil')),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, constraints) {
                  final lateral = constraints.maxWidth > 700
                      ? (constraints.maxWidth - 600) / 2
                      : 16.0;
                  return ListView(
                    padding: EdgeInsets.fromLTRB(lateral, 16, lateral, 32),
                    children: [
                      _cabecalho(),
                      const SizedBox(height: 22),
                      _cartaoNome(),
                      const SizedBox(height: 14),
                      _notaNomeOficial(),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _cabecalho() {
    final cores = Theme.of(context).colorScheme;
    final nome = _nomeController.text.trim();
    final inicial = nome.isEmpty ? '?' : nome.characters.first.toUpperCase();
    final admin = _papel == PapeisService.admin;
    final funcao = FuncaoMembro.porId(_funcao);

    return Column(
      children: [
        CircleAvatar(
          radius: 38,
          backgroundColor: cores.primaryContainer,
          child: Text(
            inicial,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: cores.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          nome.isEmpty ? 'Sem nome definido' : nome,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (_email != null && _email!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            _email!,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            Chip(
              avatar: Icon(
                admin
                    ? Icons.admin_panel_settings_rounded
                    : Icons.badge_outlined,
                size: 18,
              ),
              label: Text(admin ? 'Administrador' : 'Operador'),
              visualDensity: VisualDensity.compact,
            ),
            if (funcao != null) ChipFuncao(funcao: funcao),
          ],
        ),
        if (funcao == null) ...[
          const SizedBox(height: 6),
          Text(
            'Sem tag de função definida pelo administrador.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
          ),
        ],
      ],
    );
  }

  Widget _cartaoNome() {
    final cores = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Nome que aparece no aplicativo',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'É o nome usado nas anotações, votos e registros.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nomeController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              maxLength: 30,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (_podeSalvar) unawaited(_salvar());
              },
              decoration: const InputDecoration(
                labelText: 'Seu nome',
                prefixIcon: Icon(Icons.badge_outlined),
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: _podeSalvar ? _salvar : null,
                icon: _salvando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_salvando ? 'Salvando...' : 'Salvar nome'),
              ),
            ),
            const SizedBox(height: 10),
            if (_pendente)
              _linhaInformacao(
                icone: Icons.cloud_off_rounded,
                cor: cores.tertiary,
                texto:
                    'Salvo no aparelho. Aguardando conexão para enviar à '
                    'nuvem.',
                acao: TextButton(
                  onPressed: _enviandoPendente ? null : _enviarPendente,
                  child: Text(
                    _enviandoPendente ? 'Enviando...' : 'Tentar agora',
                  ),
                ),
              )
            else
              _linhaInformacao(
                icone: Icons.cloud_done_rounded,
                cor: cores.primary,
                texto: 'Também vale para todos os aparelhos da fábrica.',
              ),
          ],
        ),
      ),
    );
  }

  Widget _linhaInformacao({
    required IconData icone,
    required Color cor,
    required String texto,
    Widget? acao,
  }) {
    final cores = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, size: 18, color: cor),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              texto,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
          ),
        ),
        if (acao != null) acao,
      ],
    );
  }

  Widget _notaNomeOficial() {
    final cores = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cores.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: cores.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'O nome oficial fica na tabela perfis do banco e vale para todos '
              'os aparelhos. O administrador também pode ajustar por lá.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
