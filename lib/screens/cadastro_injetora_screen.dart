import 'package:material_ui/material_ui.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../models/injetora.dart';
import '../utils/haptics.dart';
import '../utils/exclusao.dart';
import '../widgets/mensagem_confirmacao.dart';
import '../widgets/secao_formulario.dart';

class CadastroInjetoraScreen extends StatefulWidget {
  final Injetora? injetora;

  const CadastroInjetoraScreen({super.key, this.injetora});

  @override
  State<CadastroInjetoraScreen> createState() => _CadastroInjetoraScreenState();
}

class _CadastroInjetoraScreenState extends State<CadastroInjetoraScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _fabricanteController = TextEditingController();
  final _obsController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;
  String? _erroNome;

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
    setState(() => _erroNome = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      await Haptico.medio();
      return;
    }

    final nome = _nomeController.text.trim();
    // Evita duplicatas: não permite duas injetoras com o mesmo nome.
    final duplicado = await DbService.instance.nomeInjetoraExiste(
      nome,
      excluiId: widget.injetora?.id,
    );
    if (duplicado) {
      if (!mounted) return;
      setState(() => _erroNome = 'Já existe uma injetora com este nome.');
      _formKey.currentState?.validate();
      await Haptico.medio();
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
      await Haptico.leve();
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
        final resultado = await SyncService.instance.sincronizar(
          nomeUsuario: nome,
        );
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

  Future<void> _excluir() async {
    final alvo = widget.injetora;
    if (alvo?.id == null) return;
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'injetoras',
      id: alvo!.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir injetora'),
        content: const Text('Tem certeza que deseja excluir esta injetora?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      final navegador = Navigator.of(context);
      await Haptico.medio();
      await DbService.instance.excluirInjetora(widget.injetora!.id!);
      if (mounted) navegador.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.injetora == null ? 'Nova injetora' : 'Editar injetora',
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_msgSucesso != null)
                MensagemConfirmacao(mensagem: _msgSucesso!),
              SecaoFormulario(
                titulo: 'Identificação',
                icone: Icons.badge_outlined,
                descricao: 'Como esta máquina é chamada na fábrica.',
                filhos: [
                  TextFormField(
                    controller: _nomeController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_erroNome != null) {
                        setState(() => _erroNome = null);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Nome ou número da máquina *',
                      hintText: 'Ex: Injetora 03',
                      prefixIcon: Icon(Icons.precision_manufacturing_outlined),
                    ),
                    validator: (valor) {
                      if (valor == null || valor.trim().isEmpty) {
                        return 'Informe o nome da máquina';
                      }
                      return _erroNome;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _fabricanteController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Fabricante / modelo (opcional)',
                      hintText: 'Ex: Arburg 520A',
                      prefixIcon: Icon(Icons.factory_outlined),
                    ),
                  ),
                ],
              ),
              SecaoFormulario(
                titulo: 'Observações',
                icone: Icons.notes_rounded,
                descricao: 'Detalhes que a equipe precisa lembrar.',
                filhos: [
                  TextFormField(
                    controller: _obsController,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Observações (opcional)',
                      hintText: 'Observações sobre esta máquina',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
              if (widget.injetora != null) ...[
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: _salvando ? null : _excluir,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  label: Text(
                    'Excluir injetora',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    side: BorderSide(
                      color: Theme.of(
                        context,
                      ).colorScheme.error.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: FilledButton.icon(
          onPressed: _salvando ? null : _salvar,
          icon: _salvando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_salvando ? 'Salvando...' : 'Salvar injetora'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ),
    );
  }
}
