import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/acesso_fabrica.dart';
import '../services/config_fabrica.dart';
import '../services/db_service.dart';

/// Cria a "empresa própria": aponta o aplicativo para outro projeto Supabase
/// e mostra o SQL de instalação para montar o banco do zero.
class ConfigurarEmpresaScreen extends StatefulWidget {
  const ConfigurarEmpresaScreen({super.key});

  @override
  State<ConfigurarEmpresaScreen> createState() =>
      _ConfigurarEmpresaScreenState();
}

class _ConfigurarEmpresaScreenState extends State<ConfigurarEmpresaScreen> {
  final _urlController = TextEditingController();
  final _chaveController = TextEditingController();
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _urlController.dispose();
    _chaveController.dispose();
    super.dispose();
  }

  bool _urlValida(String url) {
    final uri = Uri.tryParse(url);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  Future<void> _abrirSql() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const _SqlInstalacaoScreen()),
    );
  }

  Future<void> _conectar() async {
    final url = _urlController.text.trim().replaceAll(RegExp(r'/+$'), '');
    final chave = _chaveController.text.trim();

    if (!_urlValida(url)) {
      setState(() => _erro = 'Informe a URL do projeto. Exemplo: '
          'https://seuprojeto.supabase.co');
      return;
    }
    if (chave.isEmpty) {
      setState(() => _erro = 'Informe a chave publicável (anon) do projeto.');
      return;
    }

    setState(() {
      _ocupado = true;
      _erro = null;
    });

    final teste = SupabaseClient(url, chave);
    try {
      await teste.rpc('versao_fabrica').timeout(const Duration(seconds: 12));
    } on PostgrestException {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = 'O banco respondeu, mas o SQL de instalação ainda não foi '
            'executado nele. Abra "Ver o SQL de instalação", cole no SQL '
            'Editor do projeto e rode antes de conectar.';
      });
      await teste.dispose();
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = 'Não consegui falar com esse Supabase. Confira a URL e a '
            'chave publicável (anon) e se o projeto está ativo.';
      });
      await teste.dispose();
      return;
    }
    await teste.dispose();

    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Conectar à empresa nova'),
        content: const Text(
          'O aplicativo vai passar a usar este banco e os dados salvos neste '
          'aparelho (da fábrica anterior) serão apagados para não misturar.\n\n'
          'Os dados da sua fábrica original continuam intactos no banco dela.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Conectar'),
          ),
        ],
      ),
    );
    if (confirmar != true) {
      if (mounted) setState(() => _ocupado = false);
      return;
    }

    try {
      await ConfigFabrica.salvar(url: url, chave: chave);
      await AcessoFabrica.esquecer();
      await DbService.instance.limparDadosDeFabrica();
      if (mounted) Navigator.of(context).pop();
      // Troca o cliente no ar: a raiz do app se reconstrói e volta ao login.
      await ConfigFabrica.trocarProjeto(url: url, chave: chave);
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _erro = 'Configuração salva, mas não consegui reconectar: $erro';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Criar minha empresa')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              elevation: 0,
              color: cores.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.dns_outlined, color: cores.primary),
                        const SizedBox(width: 8),
                        Text(
                          'Passo a passo',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const _Passo(
                      numero: 1,
                      texto: 'Crie um projeto grátis em supabase.com.',
                    ),
                    const _Passo(
                      numero: 2,
                      texto: 'Abra o SQL Editor, cole o SQL de instalação e '
                          'execute. Ele cria todas as tabelas e gera o ID da '
                          'sua fábrica.',
                    ),
                    const _Passo(
                      numero: 3,
                      texto: 'Rode no SQL Editor "SELECT codigo FROM '
                          'public.fabricas;" para ver o ID. Guarde-o: é o que '
                          'a equipe vai digitar no app. A primeira pessoa que '
                          'entrar com esse ID vira admin.',
                    ),
                    const _Passo(
                      numero: 4,
                      texto: 'Em Settings → API, copie a "Project URL" e a '
                          'chave "anon / public".',
                    ),
                    const _Passo(
                      numero: 5,
                      texto: 'Preencha abaixo e toque em Conectar.',
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _ocupado ? null : _abrirSql,
                        icon: const Icon(Icons.description_outlined),
                        label: const Text('Ver o SQL de instalação'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enabled: !_ocupado,
              decoration: const InputDecoration(
                labelText: 'Project URL',
                hintText: 'https://seuprojeto.supabase.co',
                prefixIcon: Icon(Icons.link_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _chaveController,
              autocorrect: false,
              enableSuggestions: false,
              enabled: !_ocupado,
              decoration: const InputDecoration(
                labelText: 'Chave publicável (anon)',
                hintText: 'sb_publishable_... ou eyJ...',
                prefixIcon: Icon(Icons.vpn_key_outlined),
              ),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cores.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _erro!,
                  style: TextStyle(color: cores.onErrorContainer),
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _ocupado ? null : _conectar,
                icon: _ocupado
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_ocupado ? 'Conectando...' : 'Conectar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Passo extends StatelessWidget {
  final int numero;
  final String texto;

  const _Passo({required this.numero, required this.texto});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cores.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '$numero',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: cores.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mostra o SQL completo de instalação, pronto para copiar.
class _SqlInstalacaoScreen extends StatefulWidget {
  const _SqlInstalacaoScreen();

  @override
  State<_SqlInstalacaoScreen> createState() => _SqlInstalacaoScreenState();
}

class _SqlInstalacaoScreenState extends State<_SqlInstalacaoScreen> {
  String? _sql;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final sql = await rootBundle.loadString('assets/sql/instalacao.sql');
      if (mounted) setState(() => _sql = sql);
    } catch (e) {
      if (mounted) setState(() => _erro = 'Não consegui abrir o SQL: $e');
    }
  }

  Future<void> _copiar() async {
    final sql = _sql;
    if (sql == null) return;
    await Clipboard.setData(ClipboardData(text: sql));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('SQL copiado. Cole no SQL Editor.')),
    );
  }

  Future<void> _abrirSupabase() async {
    await launchUrl(
      Uri.parse('https://supabase.com/dashboard/new'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SQL de instalação'),
        actions: [
          IconButton(
            tooltip: 'Abrir o Supabase',
            onPressed: _abrirSupabase,
            icon: const Icon(Icons.open_in_new_rounded),
          ),
        ],
      ),
      body: _erro != null
          ? Center(child: Text(_erro!))
          : _sql == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: const Text(
                    'Copie tudo, cole no SQL Editor do seu projeto e clique em '
                    'Run. Pode rodar quantas vezes quiser.',
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      _sql!,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: _copiar,
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('Copiar SQL completo'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
