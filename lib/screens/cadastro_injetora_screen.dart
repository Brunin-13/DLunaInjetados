import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../models/injetora.dart';
import '../widgets/botao_grande.dart';
import '../widgets/mensagem_confirmacao.dart';

class CadastroInjetoraScreen extends StatefulWidget {
  final Injetora? injetora;

  const CadastroInjetoraScreen({super.key, this.injetora});

  @override
  State<CadastroInjetoraScreen> createState() => _CadastroInjetoraScreenState();
}

class _CadastroInjetoraScreenState extends State<CadastroInjetoraScreen> {
  final _nomeController = TextEditingController();
  final _fabricanteController = TextEditingController();
  final _obsController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;

  @override
  void initState() {
    super.initState();
    if (widget.injetora != null) {
      _nomeController.text = widget.injetora!.nome;
      _fabricanteController.text = widget.injetora!.fabricanteModelo ?? '';
      _obsController.text = widget.injetora!.observacoes ?? '';
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _fabricanteController.dispose();
    _obsController.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final nome = _nomeController.text.trim();
    if (nome.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o nome da injetora')),
      );
      return;
    }

    setState(() => _salvando = true);

    final injetora = Injetora(
      id: widget.injetora?.id,
      nome: nome,
      fabricanteModelo: _fabricanteController.text.trim().isEmpty
          ? null
          : _fabricanteController.text.trim(),
      observacoes: _obsController.text.trim().isEmpty
          ? null
          : _obsController.text.trim(),
      criadoEm: widget.injetora?.criadoEm,
      atualizadoEm: DateTime.now(),
    );

    if (widget.injetora == null) {
      final registroId = await DbService.instance.inserirInjetora(injetora);
      await DbService.instance.adicionarHistorico(
        tipo: 'injetora',
        tabela: 'injetoras',
        registroId: registroId,
        campo: 'criacao',
        valorNovo: nome,
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
    } else {
      await DbService.instance.atualizarInjetora(injetora);
      await DbService.instance.adicionarHistorico(
        tipo: 'injetora',
        tabela: 'injetoras',
        registroId: injetora.id!,
        campo: 'atualizacao',
        valorNovo: nome,
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
    }

    if (mounted) {
      setState(() {
        _salvando = false;
        _msgSucesso = 'Injetora salva com sucesso';
      });
      _sincronizarEmBackground();
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) Navigator.pop(context, true);
      });
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome != null && nome.isNotEmpty) {
        final resultado =
            await SyncService.instance.sincronizar(nomeUsuario: nome);
        if (mounted && resultado['sucesso'] != true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Injetora salva no aparelho; sincronização pendente: '
                '${resultado['mensagem']}',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Injetora salva no aparelho; erro ao sincronizar: $e',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:
            Text(widget.injetora == null ? 'Nova injetora' : 'Editar injetora'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            if (_msgSucesso != null)
              MensagemConfirmacao(mensagem: _msgSucesso!),
            const SizedBox(height: 16),
            TextField(
              controller: _nomeController,
              autofocus: true,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: 'Nome ou número da máquina *',
                hintText: 'Ex: Injetora 03',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                filled: true,
                fillColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _fabricanteController,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: 'Fabricante / modelo (opcional)',
                hintText: 'Ex: Arburg 520A',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                filled: true,
                fillColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _obsController,
              style: const TextStyle(fontSize: 18),
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Observações (opcional)',
                hintText: 'Observações sobre esta máquina',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                filled: true,
                fillColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 32),
            BotaoGrande(
              texto: _salvando ? 'Salvando...' : 'Salvar injetora',
              icone: Icons.save,
              onPressed: _salvando
                  ? null
                  : () {
                      _salvar();
                    },
            ),
            const SizedBox(height: 16),
            if (widget.injetora != null)
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirmar = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Excluir injetora'),
                        content: const Text(
                            'Tem certeza que deseja excluir esta injetora?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancelar'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(context, true),
                            style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red),
                            child: const Text('Excluir',
                                style: TextStyle(color: Colors.white)),
                          ),
                        ],
                      ),
                    );
                    if (confirmar == true && mounted) {
                      await DbService.instance
                          .excluirInjetora(widget.injetora!.id!);
                      Navigator.pop(context, true);
                    }
                  },
                  icon: const Icon(Icons.delete, color: Colors.red),
                  label: const Text('Excluir',
                      style: TextStyle(color: Colors.red, fontSize: 18)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
