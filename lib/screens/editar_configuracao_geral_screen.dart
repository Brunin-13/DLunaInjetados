import 'package:material_ui/material_ui.dart';

import '../models/configuracao_geral.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../utils/configuracao_geral_campos.dart';
import '../utils/exclusao.dart';

class EditarConfiguracaoGeralScreen extends StatefulWidget {
  final ConfiguracaoGeral? configuracao;

  /// Campos já preenchidos para uma ficha nova (usado ao colar uma ficha copiada).
  final List<CampoConfiguracaoGeral>? camposIniciais;

  const EditarConfiguracaoGeralScreen({
    super.key,
    this.configuracao,
    this.camposIniciais,
  });

  @override
  State<EditarConfiguracaoGeralScreen> createState() =>
      _EditarConfiguracaoGeralScreenState();
}

class _EditarConfiguracaoGeralScreenState
    extends State<EditarConfiguracaoGeralScreen> {
  final _formKey = GlobalKey<FormState>();
  final _modeloController = TextEditingController();
  final List<_CampoEditavel> _campos = [];
  bool _salvando = false;

  String? get _id => widget.configuracao?.id;

  @override
  void initState() {
    super.initState();
    var modeloLido = false;
    for (final campo
        in widget.configuracao?.campos ??
            widget.camposIniciais ??
            const <CampoConfiguracaoGeral>[]) {
      if (ehCampoModeloConfiguracaoGeral(campo.nome)) {
        if (!modeloLido) {
          _modeloController.text = campo.texto;
          modeloLido = true;
        }
        continue;
      }
      _campos.add(
        _CampoEditavel(
          nome: campo.nome,
          texto: limparValorComSufixo(
            campo.texto,
            sufixoParametroPorNome(campo.nome),
          ),
        ),
      );
    }
    if (widget.configuracao == null && _campos.isEmpty) {
      for (final parametro in parametrosPadraoConfiguracaoGeral) {
        _campos.add(_CampoEditavel(nome: parametro.nome));
      }
    }
  }

  @override
  void dispose() {
    _modeloController.dispose();
    for (final campo in _campos) {
      campo.dispose();
    }
    super.dispose();
  }

  void _adicionarCampo() {
    setState(() => _campos.add(_CampoEditavel()));
  }

  void _removerCampo(int indice) {
    final campo = _campos.removeAt(indice);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => campo.dispose());
  }

  String? _validarModelo(String? texto) {
    if ((texto ?? '').trim().isEmpty) {
      return 'Informe o modelo ou número da ficha.';
    }
    return null;
  }

  String? _validarCampoNome(int indice) {
    final nome = _campos[indice].nome.text.trim();
    final valor = _campos[indice].texto.text.trim();
    if (nome.isEmpty && valor.isEmpty) return null;
    if (nome.isEmpty) return 'Informe o nome.';
    return null;
  }

  String? _validarCampoValor(int indice) {
    final nome = _campos[indice].nome.text.trim();
    final valor = _campos[indice].texto.text.trim();
    if (nome.isEmpty && valor.isEmpty) return null;
    if (valor.isEmpty) return 'Informe o valor.';
    return null;
  }

  List<CampoConfiguracaoGeral> _lerCampos() {
    final campos = <CampoConfiguracaoGeral>[
      CampoConfiguracaoGeral(
        nome: nomeCampoModeloConfiguracaoGeral,
        texto: _modeloController.text.trim(),
      ),
    ];
    for (final campo in _campos) {
      final nome = campo.nome.text.trim();
      final valor = campo.texto.text.trim();
      if (nome.isEmpty && valor.isEmpty) continue;
      campos.add(
        CampoConfiguracaoGeral(
          nome: nome,
          texto: formatarValorParametro(valor, sufixoParametroPorNome(nome)),
        ),
      );
    }
    return campos;
  }

  Future<void> _salvar() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _salvando = true);
    try {
      final campos = _lerCampos();
      final id = await DbService.instance.salvarConfiguracaoGeral(
        campos,
        id: _id,
      );
      await DbService.instance.adicionarHistorico(
        tipo: 'parametro',
        tabela: 'configuracao_geral',
        registroId: id,
        campo: widget.configuracao == null ? 'criacao_ficha' : 'atualizacao',
        valorAntigo: widget.configuracao == null
            ? null
            : textoConfiguracaoGeral(widget.configuracao!.campos),
        valorNovo: textoConfiguracaoGeral(campos),
        contexto: 'Configuração geral · ${_modeloController.text.trim()}',
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
      await _sincronizar();
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível salvar a ficha: $erro')),
      );
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _excluir() async {
    final id = _id;
    if (id == null) return;
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'configuracao_geral',
      id: id,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir esta configuração?'),
        content: const Text('A ficha e seus parâmetros serão removidos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _salvando = true);
    try {
      final removidos = await DbService.instance.excluirConfiguracaoGeral(id);
      if (removidos == 0) {
        throw StateError('A configuração geral não foi encontrada.');
      }
      await DbService.instance.adicionarHistorico(
        tipo: 'parametro',
        tabela: 'configuracao_geral',
        registroId: id,
        campo: 'exclusao_ficha',
        valorAntigo: widget.configuracao == null
            ? null
            : textoConfiguracaoGeral(widget.configuracao!.campos),
        valorNovo: null,
        contexto: 'Configuração geral · ${_modeloController.text.trim()}',
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
      await _sincronizar();
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível excluir a ficha: $erro')),
      );
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _sincronizar() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;
      final resultado = await SyncService.instance.sincronizar(
        nomeUsuario: nome,
      );
      final temConflitos =
          resultado['conflitos'] is num && (resultado['conflitos'] as num) > 0;
      if (mounted && (resultado['sucesso'] != true || temConflitos)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              resultado['sucesso'] == true
                  ? resultado['mensagem'] as String
                  : 'Ficha salva no aparelho; sincronização pendente: '
                        '${resultado['mensagem']}',
            ),
            backgroundColor: temConflitos ? Colors.orange : null,
          ),
        );
      }
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Ficha salva no aparelho; erro ao sincronizar: $erro'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.configuracao == null
              ? 'Nova configuração'
              : 'Editar configuração',
        ),
        actions: [
          if (_id != null)
            IconButton(
              tooltip: 'Excluir configuração',
              onPressed: _salvando ? null : _excluir,
              icon: Icon(Icons.delete_outline, color: cores.error),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          children: [
            Text(
              'Cada configuração guarda um modelo e os parâmetros dele. '
              'Crie quantas quiser e preencha só o que precisar.',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 16),

            // Bloco do modelo
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _campoComRotulo(
                  rotulo: 'Modelo ou ficha',
                  child: TextFormField(
                    controller: _modeloController,
                    textCapitalization: TextCapitalization.characters,
                    validator: _validarModelo,
                    style: _estiloTexto(cores),
                    decoration: _decoracaoCampo(
                      hint: 'Ex.: 6607',
                      icone: Icons.confirmation_number_outlined,
                      cor: const Color(0xFF6A1B9A),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Bloco dos parâmetros
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.tune,
                          size: 20,
                          color: Color(0xFFF57C00),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Parâmetros',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: _salvando ? null : _adicionarCampo,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Adicionar'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ex.: Pressão, Fluxo, Zona 1, Zona 2…',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cores.onSurfaceVariant,
                      ),
                    ),
                    if (_campos.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: Text(
                            'Nenhum parâmetro. Toque em "Adicionar".',
                            style: TextStyle(color: cores.onSurfaceVariant),
                          ),
                        ),
                      ),
                    for (var indice = 0; indice < _campos.length; indice++)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.fromLTRB(12, 12, 4, 10),
                        decoration: BoxDecoration(
                          color: cores.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: cores.outlineVariant.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _campoComRotulo(
                              rotulo: 'Nome do parâmetro',
                              child: TextFormField(
                                controller: _campos[indice].nome,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                validator: (_) => _validarCampoNome(indice),
                                style: _estiloTexto(cores),
                                decoration: _decoracaoCampo(
                                  hint: 'Ex.: Zona 4',
                                  icone: Icons.label_outline,
                                  cor: cores.primary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: _campoComRotulo(
                                    rotulo: 'Valor',
                                    child: TextFormField(
                                      controller: _campos[indice].texto,
                                      validator: (_) =>
                                          _validarCampoValor(indice),
                                      style: _estiloTexto(cores),
                                      decoration: _decoracaoCampo(
                                        hint: 'Ex.: 170',
                                        cor: cores.primary,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remover parâmetro',
                                  onPressed: _salvando
                                      ? null
                                      : () => _removerCampo(indice),
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: cores.error,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 88),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: FilledButton.icon(
          onPressed: _salvando ? null : _salvar,
          icon: _salvando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined),
          label: Text(_salvando ? 'Salvando...' : 'Salvar ficha'),
        ),
      ),
    );
  }

  /// Título fixo acima do campo, sem sobrepor a borda.
  Widget _campoComRotulo({required String rotulo, required Widget child}) {
    final cores = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            rotulo,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: cores.onSurfaceVariant,
            ),
          ),
        ),
        child,
      ],
    );
  }

  /// Texto digitado com cor explícita, para não depender do tema.
  TextStyle? _estiloTexto(ColorScheme cores) {
    return Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: cores.onSurface,

      fontWeight: FontWeight.w600,
    );
  }

  InputDecoration _decoracaoCampo({
    required String hint,
    required Color cor,
    IconData? icone,
  }) {
    final cores = Theme.of(context).colorScheme;
    final borda = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: cores.outlineVariant),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: cores.onSurfaceVariant.withValues(alpha: 0.7),
      ),
      isDense: true,
      prefixIcon: icone == null ? null : Icon(icone, color: cor, size: 20),
      filled: true,
      fillColor: cores.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: borda,
      enabledBorder: borda,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cores.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cores.error),
      ),
    );
  }
}

class _CampoEditavel {
  final TextEditingController nome;
  final TextEditingController texto;

  _CampoEditavel({String nome = '', String texto = ''})
    : nome = TextEditingController(text: nome),
      texto = TextEditingController(text: texto);

  void dispose() {
    nome.dispose();
    texto.dispose();
  }
}
