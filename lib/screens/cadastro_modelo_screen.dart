import 'package:material_ui/material_ui.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../models/modelo_sapato.dart';
import '../utils/haptics.dart';
import '../utils/exclusao.dart';
import '../widgets/mensagem_confirmacao.dart';
import '../widgets/secao_formulario.dart';

class CadastroModeloScreen extends StatefulWidget {
  final ModeloSapato? modelo;

  const CadastroModeloScreen({super.key, this.modelo});

  @override
  State<CadastroModeloScreen> createState() => _CadastroModeloScreenState();
}

class _CadastroModeloScreenState extends State<CadastroModeloScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _paresPorHoraController = TextEditingController();
  final _codigoController = TextEditingController();
  final _corController = TextEditingController();
  final _obsController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;
  String? _erroNome;

  @override
  void initState() {
    super.initState();
    if (widget.modelo != null) {
      _nomeController.text = widget.modelo!.nome;
      _paresPorHoraController.text = widget.modelo!.paresPorHora ?? '';
      _codigoController.text = widget.modelo!.codigo ?? '';
      _corController.text = widget.modelo!.cor ?? '';
      _obsController.text = widget.modelo!.observacoes ?? '';
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _paresPorHoraController.dispose();
    _codigoController.dispose();
    _corController.dispose();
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
    // Evita duplicatas: não permite dois modelos com o mesmo nome.
    final duplicado = await DbService.instance.nomeModeloExiste(
      nome,
      excluiId: widget.modelo?.id,
    );
    if (duplicado) {
      if (!mounted) return;
      setState(() => _erroNome = 'Já existe um modelo com este nome.');
      _formKey.currentState?.validate();
      await Haptico.medio();
      return;
    }

    setState(() => _salvando = true);

    final modelo = ModeloSapato(
      id: widget.modelo?.id,
      nome: nome,
      paresPorHora: _paresPorHoraController.text.trim().isEmpty
          ? null
          : _paresPorHoraController.text.trim(),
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
      await Haptico.leve();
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
        final resultado = await SyncService.instance.sincronizar(
          nomeUsuario: nome,
        );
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
            content: Text('Modelo salvo no aparelho; erro ao sincronizar: $e'),
          ),
        );
      }
    }
  }

  Future<void> _excluir() async {
    final alvo = widget.modelo;
    if (alvo?.id == null) return;
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'modelos_sapato',
      id: alvo!.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir modelo'),
        content: const Text('Tem certeza que deseja excluir este modelo?'),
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
      await DbService.instance.excluirModelo(widget.modelo!.id!);
      if (mounted) navegador.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.modelo == null ? 'Novo modelo' : 'Editar modelo'),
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
                icone: Icons.checkroom_outlined,
                descricao: 'Nome, código e cor usados na produção.',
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
                      labelText: 'Nome / código do modelo *',
                      hintText: 'Ex: Tênis Feminino 42',
                      prefixIcon: Icon(Icons.checkroom_outlined),
                    ),
                    validator: (valor) {
                      if (valor == null || valor.trim().isEmpty) {
                        return 'Informe o nome do modelo';
                      }
                      return _erroNome;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _codigoController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Código interno (opcional)',
                      hintText: 'Ex: TF-042',
                      prefixIcon: Icon(Icons.qr_code_2_rounded),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _corController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Cor (opcional)',
                      hintText: 'Ex: Preto',
                      prefixIcon: Icon(Icons.palette_outlined),
                    ),
                  ),
                ],
              ),
              SecaoFormulario(
                titulo: 'Produção',
                icone: Icons.speed_rounded,
                descricao: 'Ritmo esperado desta referência.',
                filhos: [
                  TextFormField(
                    controller: _paresPorHoraController,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Pares por hora (opcional)',
                      hintText: 'Ex: 120 ou 100-130',
                      helperText: 'Aparece como descrição do modelo na lista',
                      helperMaxLines: 2,
                      prefixIcon: Icon(Icons.speed_outlined),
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
                      hintText: 'Observações sobre este modelo',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
              if (widget.modelo != null) ...[
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: _salvando ? null : _excluir,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  label: Text(
                    'Excluir modelo',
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
          label: Text(_salvando ? 'Salvando...' : 'Salvar modelo'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ),
    );
  }
}
