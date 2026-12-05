import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/paleta.dart';
import '../services/db_service.dart';
import '../services/perfil_service.dart';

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
  bool _carregando = true;
  bool _salvando = false;
  bool _alterou = false;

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
    if (!mounted) return;
    setState(() {
      _nomeController.text = nome;
      _email = email;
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
    setState(() => _salvando = true);
    try {
      await DbService.instance.salvarNomeUsuario(nome);
      final enviou = await PerfilService.salvarNome(nome);
      if (!mounted) return;
      setState(() => _alterou = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            enviou
                ? 'Nome salvo na sua conta.'
                : 'Nome salvo no aparelho. Sem internet, ele será enviado '
                      'na próxima sincronização.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final inicial = _nomeController.text.trim().isEmpty
        ? '?'
        : _nomeController.text.trim().characters.first.toUpperCase();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_alterou);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Meu Perfil')),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 38,
                      backgroundColor: cores.primaryContainer,
                      child: Text(
                        inicial,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: cores.onPrimaryContainer,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _nomeController.text.trim().isEmpty
                        ? 'Sem nome definido'
                        : _nomeController.text.trim(),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (_email != null && _email!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      _email!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cores.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Nome que aparece no aplicativo',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'É o nome usado nas anotações, votos e registros.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: cores.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _nomeController,
                            textCapitalization: TextCapitalization.words,
                            maxLength: 30,
                            onChanged: (_) => setState(() {}),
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
                              onPressed: _salvando ? null : _salvar,
                              icon: _salvando
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.check_rounded),
                              label: Text(
                                _salvando ? 'Salvando...' : 'Salvar nome',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.info_outline_rounded,
                        color: Paleta.pendente,
                      ),
                      title: Text('Nome na nuvem'),
                      subtitle: Text(
                        'O nome fica na tabela perfis do banco e vale para '
                        'todos os aparelhos. Se a conta ainda não tiver nome, '
                        'o administrador também pode definir por lá.',
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
