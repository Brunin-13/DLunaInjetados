import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../widgets/mensagem_confirmacao.dart';
import 'cadastro_injetora_screen.dart';
import 'injetora_detalhe_screen.dart';

class InjetorasScreen extends StatefulWidget {
  const InjetorasScreen({super.key});

  @override
  State<InjetorasScreen> createState() => _InjetorasScreenState();
}

class _InjetorasScreenState extends State<InjetorasScreen> {
  List<Injetora> _injetoras = [];
  bool _carregando = true;
  String? _msgSucesso;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final lista = await DbService.instance.getInjetoras();
    if (mounted)
      setState(() {
        _injetoras = lista;
        _carregando = false;
      });
  }

  Future<void> _excluirInjetora(Injetora injetora) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir injetora'),
        content: Text(
          'Tem certeza que deseja excluir "${injetora.nome}"?\n\nTodos os modelos vinculados e parâmetros também serão removidos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Excluir', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await DbService.instance.excluirInjetora(injetora.id!);
      _carregar();
      setState(() => _msgSucesso = 'Injetora excluída');
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _msgSucesso = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        if (_msgSucesso != null) MensagemConfirmacao(mensagem: _msgSucesso!),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Equipamentos',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Máquinas cadastradas na produção',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Chip(
                avatar: const Icon(Icons.factory_outlined, size: 17),
                label: Text('${_injetoras.length}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Expanded(
          child: _injetoras.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.factory, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('Nenhuma injetora cadastrada'),
                      Text(
                        'Toque em "+" para adicionar',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _injetoras.length,
                  itemBuilder: (context, index) {
                    final inv = _injetoras[index];
                    return _itemInjetora(inv);
                  },
                ),
        ),
      ],
    );
  }

  Widget _itemInjetora(Injetora inv) {
    return FutureBuilder<int>(
      future: DbService.instance.contarModelosPorInjetora(inv.id!),
      builder: (context, snapshot) {
        final qtdModelos = snapshot.data ?? 0;
        final cores = Theme.of(context).colorScheme;
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: CircleAvatar(
              backgroundColor: cores.primaryContainer,
              foregroundColor: cores.onPrimaryContainer,
              child: const Icon(Icons.factory_outlined),
            ),
            title: Text(
              inv.nome,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (inv.fabricanteModelo != null &&
                    inv.fabricanteModelo!.isNotEmpty)
                  Text('${inv.fabricanteModelo}'),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.checkroom, size: 16, color: Colors.grey),
                    const SizedBox(width: 6),
                    Text(
                      '$qtdModelos modelo(s) vinculado(s)',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit, color: Color(0xFF1F6FEB)),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CadastroInjetoraScreen(injetora: inv),
                    ),
                  ).then((_) => _carregar()),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _excluirInjetora(inv),
                ),
              ],
            ),
            onTap: () => _abrirInjetora(inv),
          ),
        );
      },
    );
  }

  Future<void> _abrirInjetora(Injetora injetora) async {
    try {
      await DbService.instance.registrarAberturaInjetora(injetora.id!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível registrar o acesso: $e')),
        );
      }
    }
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => InjetoraDetalheScreen(injetora: injetora),
      ),
    );
  }
}
