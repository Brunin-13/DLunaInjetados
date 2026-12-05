import 'package:material_ui/material_ui.dart';
import '../services/db_service.dart';
import '../models/calcado.dart';
import '../utils/haptics.dart';
import '../widgets/mensagem_confirmacao.dart';
import '../widgets/secao_formulario.dart';

class CadastroCalcadoScreen extends StatefulWidget {
  final String modeloId;
  final Calcado? calcado;
  final VoidCallback? onSalvo;

  const CadastroCalcadoScreen({
    super.key,
    required this.modeloId,
    this.calcado,
    this.onSalvo,
  });

  @override
  State<CadastroCalcadoScreen> createState() => _CadastroCalcadoScreenState();
}

class _CadastroCalcadoScreenState extends State<CadastroCalcadoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _numeracaoController = TextEditingController();
  final _pesoController = TextEditingController();
  final _obsController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;
  String? _erroNumeracao;

  @override
  void initState() {
    super.initState();
    final calcado = widget.calcado;
    if (calcado != null) {
      _numeracaoController.text = calcado.numeracao;
      _pesoController.text = calcado.pesoGramas?.toString() ?? '';
      _obsController.text = calcado.observacoes ?? '';
    }
  }

  @override
  void dispose() {
    _numeracaoController.dispose();
    _pesoController.dispose();
    _obsController.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    setState(() => _erroNumeracao = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      await Haptico.medio();
      return;
    }

    final numeracao = _numeracaoController.text.trim();
    final pesoTexto = _pesoController.text.trim().replaceAll(',', '.');
    final pesoGramas = pesoTexto.isEmpty ? null : double.tryParse(pesoTexto);

    final jaExiste = await DbService.instance.numeracaoExisteNoModelo(
      widget.modeloId,
      numeracao,
      excluiId: widget.calcado?.id,
    );
    if (!mounted) return;
    if (jaExiste) {
      setState(
        () => _erroNumeracao =
            'Numeração $numeracao já cadastrada para este modelo.',
      );
      _formKey.currentState?.validate();
      await Haptico.medio();
      return;
    }

    setState(() => _salvando = true);

    final calcado = Calcado(
      id: widget.calcado?.id,
      modeloId: widget.modeloId,
      numeracao: numeracao,
      pesoGramas: pesoGramas,
      observacoes: _obsController.text.trim().isEmpty
          ? null
          : _obsController.text.trim(),
      criadoEm: widget.calcado?.criadoEm,
      atualizadoEm: widget.calcado?.atualizadoEm,
    );

    try {
      if (widget.calcado == null) {
        await DbService.instance.inserirCalcado(calcado);
      } else {
        await DbService.instance.atualizarCalcado(calcado);
      }

      if (!mounted) return;
      await Haptico.leve();
      if (!mounted) return;
      widget.onSalvo?.call();
      if (widget.calcado != null) {
        Navigator.pop(context, true);
        return;
      }

      setState(() {
        _salvando = false;
        _msgSucesso = 'Calçado $numeracao cadastrado';
        _numeracaoController.clear();
        _pesoController.clear();
        _obsController.clear();
      });
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _msgSucesso = null);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível salvar o calçado: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.calcado == null ? 'Novo calçado' : 'Editar calçado'),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SecaoFormulario(
                titulo: 'Numeração',
                icone: Icons.straighten_rounded,
                descricao: 'Tamanho e peso desta referência.',
                filhos: [
                  TextFormField(
                    controller: _numeracaoController,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      if (_erroNumeracao != null) {
                        setState(() => _erroNumeracao = null);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Numeração *',
                      hintText: 'Ex: 38',
                      prefixIcon: Icon(Icons.numbers_rounded),
                    ),
                    validator: (valor) {
                      if (valor == null || valor.trim().isEmpty) {
                        return 'Informe a numeração';
                      }
                      return _erroNumeracao;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _pesoController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Peso real do calçado (opcional)',
                      hintText: 'Ex.: 245',
                      prefixIcon: Icon(Icons.scale_outlined),
                      suffixText: 'g',
                    ),
                    validator: (valor) {
                      final texto = (valor ?? '').trim().replaceAll(',', '.');
                      if (texto.isEmpty) return null;
                      final peso = double.tryParse(texto);
                      if (peso == null || !peso.isFinite || peso <= 0) {
                        return 'Informe um peso maior que zero';
                      }
                      return null;
                    },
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
                      hintText: 'Observações sobre esta numeração',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
              if (_msgSucesso != null) ...[
                const SizedBox(height: 4),
                MensagemConfirmacao(mensagem: _msgSucesso!),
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
          label: Text(
            _salvando
                ? 'Salvando...'
                : widget.calcado == null
                ? 'Salvar e adicionar outra'
                : 'Salvar alterações',
          ),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        ),
      ),
    );
  }
}
