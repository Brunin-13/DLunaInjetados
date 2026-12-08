import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/acesso_fabrica.dart';
import 'configurar_empresa_screen.dart';

/// Porta de entrada: depois do login a pessoa informa o ID da fábrica.
///
/// Sem o ID correto o banco não libera nenhum dado (RLS), então esta tela é
/// só a parte visível da trava.
class EntrarFabricaScreen extends StatefulWidget {
  final VoidCallback onEntrou;

  const EntrarFabricaScreen({super.key, required this.onEntrou});

  @override
  State<EntrarFabricaScreen> createState() => _EntrarFabricaScreenState();
}

class _EntrarFabricaScreenState extends State<EntrarFabricaScreen> {
  final _codigoController = TextEditingController();
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _codigoController.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    final codigo = _codigoController.text.trim();
    if (codigo.isEmpty) {
      setState(() => _erro = 'Digite o ID da fábrica.');
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      final info = await AcessoFabrica.entrar(codigo);
      if (!mounted) return;
      setState(() => _ocupado = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bem-vindo à ${info.nome}.')),
      );
      widget.onEntrou();
    } on AcessoFabricaException catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.mensagem;
        _ocupado = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível entrar: $e';
        _ocupado = false;
      });
    }
  }

  Future<void> _criarEmpresa() async {
    final conectou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ConfigurarEmpresaScreen()),
    );
    if (conectou == true) {
      widget.onEntrou();
    }
  }

  Future<void> _sairDaConta() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair da conta'),
        content: const Text(
          'Deseja sair da conta neste aparelho? Os dados salvos continuam '
          'no banco local.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    await Supabase.instance.client.auth.signOut();
    await AcessoFabrica.esquecer();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: escuro
                ? [const Color(0xFF0E1720), const Color(0xFF13252F)]
                : [const Color(0xFFE8F1F5), const Color(0xFFF7FAFC)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [cores.primary, cores.secondary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Icon(
                          Icons.key_rounded,
                          size: 36,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'ID da fábrica',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Digite o ID que a sua fábrica usa para liberar os '
                        'dados. Exemplo: Dluna242006\$',
                        style: TextStyle(color: cores.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _codigoController,
                        autofocus: true,
                        textInputAction: TextInputAction.done,
                        autocorrect: false,
                        enableSuggestions: false,
                        onSubmitted: (_) => _ocupado ? null : _entrar(),
                        decoration: const InputDecoration(
                          labelText: 'ID da fábrica',
                          prefixIcon: Icon(Icons.badge_outlined),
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
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: cores.onErrorContainer,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _erro!,
                                  style: TextStyle(
                                    color: cores.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: _ocupado ? null : _entrar,
                          child: _ocupado
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Entrar na fábrica'),
                        ),
                      ),
                      if (email.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Conta: $email',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cores.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 4),
                      Text(
                        'Não tem vínculo com esta fábrica?',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cores.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          onPressed: _ocupado ? null : _criarEmpresa,
                          icon: const Icon(Icons.add_business_outlined),
                          label: const Text('Criar minha própria empresa'),
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        onPressed: _ocupado ? null : _sairDaConta,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Sair da conta'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
