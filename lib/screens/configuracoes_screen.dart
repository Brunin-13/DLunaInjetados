import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

class ConfiguracoesScreen extends StatefulWidget {
  final bool modoEscuro;
  final Future<void> Function(bool) onModoEscuroAlterado;

  const ConfiguracoesScreen({
    super.key,
    required this.modoEscuro,
    required this.onModoEscuroAlterado,
  });

  @override
  State<ConfiguracoesScreen> createState() => _ConfiguracoesScreenState();
}

class _ConfiguracoesScreenState extends State<ConfiguracoesScreen> {
  late final Future<PackageInfo> _informacoesApp = PackageInfo.fromPlatform();
  bool _salvandoTema = false;
  late bool _modoEscuro = widget.modoEscuro;

  Future<void> _alterarTema(bool modoEscuro) async {
    final temaAnterior = _modoEscuro;
    setState(() {
      _salvandoTema = true;
      _modoEscuro = modoEscuro;
    });
    try {
      await widget.onModoEscuroAlterado(modoEscuro);
    } catch (e) {
      if (mounted) {
        setState(() => _modoEscuro = temaAnterior);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível salvar o tema: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _salvandoTema = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: SwitchListTile(
                      secondary: const Icon(Icons.dark_mode),
                      title: const Text('Modo escuro'),
                      subtitle: Text(
                        _salvandoTema
                            ? 'Salvando preferência...'
                            : 'Ative para usar o tema escuro',
                      ),
                      value: _modoEscuro,
                      onChanged: _salvandoTema ? null : _alterarTema,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12, top: 8),
              child: FutureBuilder<PackageInfo>(
                future: _informacoesApp,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Tooltip(
                      message: snapshot.error.toString(),
                      child: const Text('Versão indisponível'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  }
                  final info = snapshot.data!;
                  return Text(
                    'Versão ${info.version} (${info.buildNumber})',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
