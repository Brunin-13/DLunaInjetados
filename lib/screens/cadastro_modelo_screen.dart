import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../models/modelo_sapato.dart';
import '../widgets/botao_grande.dart';
import '../widgets/mensagem_confirmacao.dart';

class CadastroModeloScreen extends StatefulWidget {
  final ModeloSapato? modelo;

  const CadastroModeloScreen({super.key, this.modelo});

  @override
  State<CadastroModeloScreen> createState() => _CadastroModeloScreenState();
}

class _CadastroModeloScreenState extends State<CadastroModeloScreen> {
  final _nomeController = TextEditingController();
  final _codigoController = TextEditingController();
  final _corController = TextEditingController();
  final _obsController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;

  @override
  void initState() {
    super.initState();
    if (widget.modelo != null) {
      _nomeController.text = widget.modelo!.nome;
      _codigoController.text = widget.modelo!.codigo ?? '';
      _corController.text = widget.modelo!.cor ?? '';
      _obsController.text = widget.modelo!.observacoes ?? '';
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _codigoController.dispose();
    _corController.dispose();
    _obsController.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final nome = _nomeController.text.trim();
    if (nome.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o nome do modelo')),
      );
      return;
    }

    setState(() => _salvando = true);

    final modelo = ModeloSapato(
      id: widget.modelo?.id,
      nome: nome,
      codigo: _codigoController.text.trim().isEmpty
          ? null
          : _codigoController.text.trim(),
      cor: _corController.text.trim().isEmpty
          ? null
          : _corController.text.trim(),
      observacoes: _obsController.text.trim().isEmpty
          ? null
          : _obsController.text.trim(),
      criadoEm: widget.modelo?.criadoEm,
      atualizadoEm: DateTime.now(),
    );

    if (widget.modelo == null) {
      final registroId = await DbService.instance.inserirModelo(modelo);
      await DbService.instance.adicionarHistorico(
        tipo: 'modelo',
        tabela: 'modelos_sapato',
        registroId: registroId,
        campo: 'criacao',
        valorNovo: nome,
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
    } else {
      await DbService.instance.atualizarModelo(modelo);
      await DbService.instance.adicionarHistorico(
        tipo: 'modelo',
        tabela: 'modelos_sapato',
        registroId: modelo.id!,
        campo: 'atualizacao',
        valorNovo: nome,
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
    }

    if (mounted) {
      setState(() {
        _salvando = false;
        _msgSucesso = 'Modelo salvo com sucesso';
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
                'Modelo salvo no aparelho; sincronização pendente: '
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
              'Modelo salvo no aparelho; erro ao sincronizar: $e',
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
        title: Text(widget.modelo == null ? 'Novo modelo' : 'Editar modelo'),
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
                labelText: 'Nome / código do modelo *',
                hintText: 'Ex: Tênis Feminino 42',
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
              controller: _codigoController,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: 'Código interno (opcional)',
                hintText: 'Ex: TF-042',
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
              controller: _corController,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: 'Cor (opcional)',
                hintText: 'Ex: Preto',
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
                hintText: 'Observações sobre este modelo',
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
              texto: _salvando ? 'Salvando...' : 'Salvar modelo',
              icone: Icons.save,
              onPressed: _salvando
                  ? null
                  : () {
                      _salvar();
                    },
            ),
            const SizedBox(height: 16),
            if (widget.modelo != null)
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirmar = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Excluir modelo'),
                        content: const Text(
                            'Tem certeza que deseja excluir este modelo?'),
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
                          .excluirModelo(widget.modelo!.id!);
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
