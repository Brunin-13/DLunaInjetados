import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../models/calcado.dart';
import '../widgets/mensagem_confirmacao.dart';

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
  final _numeracaoController = TextEditingController();
  final _pesoController = TextEditingController();
  final _obsController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;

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
    final numeracao = _numeracaoController.text.trim();
    final pesoTexto = _pesoController.text.trim().replaceAll(',', '.');
    final pesoGramas = pesoTexto.isEmpty ? null : double.tryParse(pesoTexto);
    if (numeracao.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe a numeração')),
      );
      return;
    }
    if (pesoTexto.isNotEmpty &&
        (pesoGramas == null || !pesoGramas.isFinite || pesoGramas <= 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe um peso válido, maior que zero'),
        ),
      );
      return;
    }

    final jaExiste = await DbService.instance.numeracaoExisteNoModelo(
      widget.modeloId,
      numeracao,
      excluiId: widget.calcado?.id,
    );
    if (!mounted) return;
    if (jaExiste) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text('Numeração $numeracao já cadastrada para este modelo')),
      );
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
      Future.delayed(const Duration(seconds: 1), () {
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 16),
            TextField(
              controller: _numeracaoController,
              autofocus: true,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: 'Numeração *',
                hintText: 'Ex: 38',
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
              controller: _pesoController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: 'Peso real do calçado (g, opcional)',
                hintText: 'Ex.: 245',
                prefixIcon: const Icon(Icons.scale),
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
                hintText: 'Observações sobre esta numeração',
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
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: _salvando ? null : _salvar,
                icon: const Icon(Icons.save),
                label: Text(
                  _salvando
                      ? 'Salvando...'
                      : widget.calcado == null
                          ? 'Salvar e adicionar outra'
                          : 'Salvar alterações',
                ),
              ),
            ),
            if (_msgSucesso != null) ...[
              const SizedBox(height: 16),
              MensagemConfirmacao(mensagem: _msgSucesso!),
            ],
          ],
        ),
      ),
    );
  }
}
