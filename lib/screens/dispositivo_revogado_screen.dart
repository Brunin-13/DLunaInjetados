import 'package:material_ui/material_ui.dart';

/// Tela exibida quando o administrador revoga este aparelho.
class DispositivoRevogadoScreen extends StatefulWidget {
  const DispositivoRevogadoScreen({
    super.key,
    required this.onVerificar,
    required this.onSair,
  });

  final Future<void> Function() onVerificar;
  final Future<void> Function() onSair;

  @override
  State<DispositivoRevogadoScreen> createState() =>
      _DispositivoRevogadoScreenState();
}

class _DispositivoRevogadoScreenState extends State<DispositivoRevogadoScreen> {
  bool _verificando = false;
  bool _saindo = false;

  Future<void> _verificar() async {
    setState(() => _verificando = true);
    try {
      await widget.onVerificar();
    } finally {
      if (mounted) setState(() => _verificando = false);
    }
  }

  Future<void> _sair() async {
    setState(() => _saindo = true);
    try {
      await widget.onSair();
    } finally {
      if (mounted) setState(() => _saindo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 42,
                  backgroundColor: cores.errorContainer,
                  child: Icon(
                    Icons.phonelink_erase_rounded,
                    size: 44,
                    color: cores.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Este aparelho foi revogado',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'O administrador da fábrica bloqueou o acesso deste aparelho. '
                  'Isso costuma ser feito quando o celular foi perdido, '
                  'trocado ou emprestado.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cores.onSurfaceVariant, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  'Se foi engano, peça ao administrador para autorizar este '
                  'aparelho de novo. Depois, saia da conta e entre outra vez: '
                  'a sessão antiga foi encerrada no servidor.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cores.onSurfaceVariant, height: 1.5),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _verificando ? null : _verificar,
                    icon: _verificando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                    label: Text(
                      _verificando ? 'Verificando...' : 'Verificar de novo',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saindo ? null : _sair,
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(_saindo ? 'Saindo...' : 'Sair da conta'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
