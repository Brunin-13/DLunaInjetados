import 'package:material_ui/material_ui.dart';
import '../models/matriz.dart';
import '../services/db_service.dart';
import '../utils/haptics.dart';
import '../widgets/secao_formulario.dart';

class CadastroMatrizScreen extends StatefulWidget {
  final String modeloId;
  final Matriz? matriz;

  const CadastroMatrizScreen({super.key, required this.modeloId, this.matriz});

  @override
  State<CadastroMatrizScreen> createState() => _CadastroMatrizScreenState();
}

class _CadastroMatrizScreenState extends State<CadastroMatrizScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nomeController;
  late final TextEditingController _bicoController;
  bool _salvando = false;
  String? _erroNome;

  @override
  void initState() {
    super.initState();
    _nomeController = TextEditingController(text: widget.matriz?.nome ?? '');
    _bicoController = TextEditingController(
      text: widget.matriz == null ? '' : _formatarBico(widget.matriz!.bicoMm),
    );
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _bicoController.dispose();
    super.dispose();
  }

  String _formatarBico(double valor) {
    return valor == valor.truncateToDouble()
        ? valor.toInt().toString()
        : valor.toString();
  }

  Future<void> _salvar() async {
    setState(() => _erroNome = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      await Haptico.medio();
      return;
    }

    final nome = _nomeController.text.trim();
    final bicoTexto = _bicoController.text.trim().replaceAll(',', '.');
    final bico = double.parse(bicoTexto);

    final jaExiste = await DbService.instance.matrizNomeExisteNoModelo(
      widget.modeloId,
      nome,
      excluiId: widget.matriz?.id,
    );
    if (!mounted) return;
    if (jaExiste) {
      setState(() => _erroNome = 'Já existe uma matriz "$nome" neste modelo.');
      _formKey.currentState?.validate();
      await Haptico.medio();
      return;
    }

    setState(() => _salvando = true);

    final matriz = Matriz(
      id: widget.matriz?.id,
      modeloId: widget.modeloId,
      nome: nome,
      bicoMm: bico,
      criadoEm: widget.matriz?.criadoEm,
      atualizadoEm: widget.matriz?.atualizadoEm,
    );

    try {
      if (widget.matriz == null) {
        await DbService.instance.inserirMatriz(matriz);
      } else {
        await DbService.instance.atualizarMatriz(matriz);
      }
      await Haptico.leve();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível salvar a matriz: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.matriz == null ? 'Nova matriz' : 'Editar matriz'),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SecaoFormulario(
                titulo: 'Dados da matriz',
                icone: Icons.grid_view_rounded,
                descricao: 'Identificação e diâmetro do bico.',
                filhos: [
                  TextFormField(
                    controller: _nomeController,
                    autofocus: widget.matriz == null,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_erroNome != null) {
                        setState(() => _erroNome = null);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Nome da matriz *',
                      hintText: 'Ex: Matriz 1',
                      prefixIcon: Icon(Icons.grid_view),
                    ),
                    validator: (valor) {
                      if (valor == null || valor.trim().isEmpty) {
                        return 'Informe o nome da matriz';
                      }
                      return _erroNome;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _bicoController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _salvando ? null : _salvar(),
                    decoration: const InputDecoration(
                      labelText: 'Bico *',
                      hintText: 'Ex: 2,5',
                      helperText:
                          'Diâmetro do bico em milímetros, maior que zero.',
                      helperMaxLines: 2,
                      prefixIcon: Icon(Icons.settings_input_component),
                      suffixText: 'mm',
                    ),
                    validator: (valor) {
                      final texto = (valor ?? '').trim().replaceAll(',', '.');
                      if (texto.isEmpty) return 'Informe o bico em mm';
                      final bico = double.tryParse(texto);
                      if (bico == null || !bico.isFinite || bico <= 0) {
                        return 'Use um valor maior que zero';
                      }
                      return null;
                    },
                  ),
                ],
              ),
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
          label: Text(
            _salvando
                ? 'Salvando...'
                : widget.matriz == null
                ? 'Salvar matriz'
                : 'Salvar alterações',
          ),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ),
    );
  }
}
