import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../widgets/botao_grande.dart';
import 'home_screen.dart';

class IdentificacaoScreen extends StatefulWidget {
  final Future<void> Function(bool) onThemeChanged;

  const IdentificacaoScreen({
    super.key,
    required this.onThemeChanged,
  });

  @override
  State<IdentificacaoScreen> createState() => _IdentificacaoScreenState();
}

class _IdentificacaoScreenState extends State<IdentificacaoScreen> {
  final _nomeController = TextEditingController();
  bool _salvando = false;

  @override
  void dispose() {
    _nomeController.dispose();
    super.dispose();
  }

  Future<void> _salvarNome() async {
    final nome = _nomeController.text.trim();
    if (nome.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Digite seu nome para identificação')),
      );
      return;
    }

    setState(() => _salvando = true);
    try {
      await DbService.instance.salvarNomeUsuario(nome);
      if (mounted) {
        setState(() => _salvando = false);
        Navigator.of(context).pushReplacement<void, void>(
          MaterialPageRoute(
            builder: (_) => HomeScreen(
              onThemeChanged: widget.onThemeChanged,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível salvar seu nome: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.factory,
                  size: 80,
                  color: Color(0xFF1F6FEB),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Bem-vindo',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Digite seu nome para identificar os registros',
                  style: TextStyle(
                    fontSize: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _nomeController,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(fontSize: 20),
                  decoration: InputDecoration(
                    labelText: 'Nome para identificação',
                    hintText: 'Ex.: João Silva',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 18,
                    ),
                    filled: true,
                    fillColor:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                  ),
                  onSubmitted: (_) => _salvarNome(),
                ),
                const SizedBox(height: 24),
                BotaoGrande(
                  texto: 'Começar',
                  icone: Icons.person,
                  onPressed: _salvando
                      ? null
                      : () {
                          _salvarNome();
                        },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
