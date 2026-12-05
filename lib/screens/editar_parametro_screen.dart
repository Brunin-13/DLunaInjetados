import 'package:material_ui/material_ui.dart';
import '../config/paleta.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/parametro.dart';
import '../widgets/mensagem_confirmacao.dart';
import '../config/unidades.dart';

class EditarParametroScreen extends StatefulWidget {
  final Injetora injetora;
  final Calcado calcado;
  final ModeloSapato modelo;
  final Parametro? parametroExistente;
  final String? categoria;

  const EditarParametroScreen({
    super.key,
    required this.injetora,
    required this.calcado,
    required this.modelo,
    this.parametroExistente,
    this.categoria,
  });

  @override
  State<EditarParametroScreen> createState() => _EditarParametroScreenState();
}

class _EditarParametroScreenState extends State<EditarParametroScreen> {
  final _dosagemController = TextEditingController();
  final _fluxoController = TextEditingController();
  final _pressaoController = TextEditingController();
  final _tempoController = TextEditingController();
  final _obsController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;

  @override
  void initState() {
    super.initState();
    if (widget.parametroExistente != null) {
      final p = widget.parametroExistente!;
      if (p.dosagemGramas != null) {
        _dosagemController.text = p.dosagemGramas!.toString();
      }
      if (p.fluxo != null) _fluxoController.text = p.fluxo!.toString();
      if (p.pressao != null) _pressaoController.text = p.pressao!.toString();
      if (p.tempoCicloSegundos != null) {
        _tempoController.text = p.tempoCicloSegundos.toString();
      }
      if (p.observacao != null) _obsController.text = p.observacao!;
    }
  }

  @override
  void dispose() {
    _dosagemController.dispose();
    _fluxoController.dispose();
    _pressaoController.dispose();
    _tempoController.dispose();
    _obsController.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final dosagem = _valorCategoria(
      'dosagem',
      _dosagemController,
      widget.parametroExistente?.dosagemGramas,
    );
    if (_campoAtivo('dosagem') &&
        _dosagemController.text.trim().isNotEmpty &&
        dosagem == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um valor válido para dosagem')),
      );
      return;
    }
    final fluxo = _valorCategoria(
      'fluxo',
      _fluxoController,
      widget.parametroExistente?.fluxo,
    );
    if (_campoAtivo('fluxo') &&
        _fluxoController.text.trim().isNotEmpty &&
        fluxo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um valor válido para fluxo')),
      );
      return;
    }
    final pressao = _valorCategoria(
      'pressao',
      _pressaoController,
      widget.parametroExistente?.pressao,
    );
    if (_campoAtivo('pressao') &&
        _pressaoController.text.trim().isNotEmpty &&
        pressao == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um valor válido para pressão')),
      );
      return;
    }
    final tempo = widget.categoria == null
        ? int.tryParse(_tempoController.text.trim())
        : widget.parametroExistente?.tempoCicloSegundos;

    setState(() => _salvando = true);

    try {
      final parametro = Parametro(
        id: widget.parametroExistente?.id,
        injetoraId: widget.injetora.id!,
        calcadoId: widget.calcado.id!,
        dosagemGramas: dosagem,
        fluxo: fluxo,
        pressao: pressao,
        tempoCicloSegundos: tempo,
        observacao: widget.categoria == null
            ? (_obsController.text.trim().isEmpty
                  ? null
                  : _obsController.text.trim())
            : widget.parametroExistente?.observacao,
        criadoEm: widget.parametroExistente?.criadoEm,
        atualizadoEm: DateTime.now(),
      );

      final jaExistia = widget.parametroExistente != null;

      if (jaExistia) {
        await DbService.instance.atualizarParametro(parametro);
        await DbService.instance.adicionarHistorico(
          tipo: 'parametro',
          tabela: 'parametros',
          registroId: parametro.id!,
          campo: 'atualizacao',
          valorAntigo: widget.parametroExistente != null
              ? 'dosagem=${widget.parametroExistente!.dosagemGramas}, fluxo=${widget.parametroExistente!.fluxo}, pressao=${widget.parametroExistente!.pressao}'
              : null,
          valorNovo:
              'dosagem=${parametro.dosagemGramas}, fluxo=${parametro.fluxo}, pressao=${parametro.pressao}',
          contexto:
              '${widget.injetora.nome} · ${widget.modelo.nome} · Calçado ${widget.calcado.numeracao}',
          nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
        );
      } else {
        final registroId = await DbService.instance.inserirParametro(parametro);
        await DbService.instance.adicionarHistorico(
          tipo: 'parametro',
          tabela: 'parametros',
          registroId: registroId,
          campo: 'criacao',
          valorNovo:
              'dosagem=${parametro.dosagemGramas}, fluxo=${parametro.fluxo}, pressao=${parametro.pressao}',
          contexto:
              '${widget.injetora.nome} · ${widget.modelo.nome} · Calçado ${widget.calcado.numeracao}',
          nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
        );
      }

      if (mounted) {
        setState(() {
          _salvando = false;
          _msgSucesso = 'Valores salvos';
        });
        Future.delayed(const Duration(seconds: 1), () {
          if (mounted) Navigator.pop(context, true);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erro ao salvar: $e')));
      }
    }
  }

  bool _campoAtivo(String categoria) =>
      widget.categoria == null || widget.categoria == categoria;

  double? _valorCategoria(
    String categoria,
    TextEditingController controller,
    double? valorExistente,
  ) {
    return _campoAtivo(categoria)
        ? double.tryParse(controller.text.trim())
        : valorExistente;
  }

  Widget _campoDeCategoria() {
    switch (widget.categoria) {
      case 'dosagem':
        return _campoNumerico(
          'Dosagem (${Unidades.dosagem})',
          _dosagemController,
          icon: Icons.fitness_center,
          cor: Paleta.dosagem,
        );
      case 'fluxo':
        return _campoNumerico(
          'Fluxo (${Unidades.fluxo})',
          _fluxoController,
          icon: Icons.water_drop,
          cor: Paleta.fluxo,
        );
      case 'pressao':
        return _campoNumerico(
          'Pressão (${Unidades.pressao})',
          _pressaoController,
          icon: Icons.speed,
          cor: Paleta.pressao,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.categoria ?? 'Valores'} - '
          '${widget.calcado.numeracao}',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            if (_msgSucesso != null)
              MensagemConfirmacao(mensagem: _msgSucesso!),
            const SizedBox(height: 16),
            Text(
              '${widget.injetora.nome} · ${widget.modelo.nome} · Calçado ${widget.calcado.numeracao}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            if (widget.categoria == null) ...[
              _campoNumerico(
                'Dosagem (${Unidades.dosagem})',
                _dosagemController,
                icon: Icons.fitness_center,
                cor: Paleta.dosagem,
              ),
              const SizedBox(height: 16),
              _campoNumerico(
                'Fluxo (${Unidades.fluxo})',
                _fluxoController,
                icon: Icons.water_drop,
                cor: Paleta.fluxo,
              ),
              const SizedBox(height: 16),
              _campoNumerico(
                'Pressão (${Unidades.pressao})',
                _pressaoController,
                icon: Icons.speed,
                cor: Paleta.pressao,
              ),
              const SizedBox(height: 16),
            ] else ...[
              _campoDeCategoria(),
              const SizedBox(height: 16),
            ],
            if (widget.categoria == null) ...[
              _campoNumerico(
                'Tempo de ciclo (s, opcional)',
                _tempoController,
                icon: Icons.timer,
                cor: Paleta.tempoCiclo,
                inteiro: true,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _obsController,
                style: Theme.of(context).textTheme.titleLarge,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Observações (opcional)',
                  hintText: 'Observações sobre este parâmetro',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 18,
                  ),
                  filled: true,
                  fillColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest,
                ),
              ),
            ],
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton.icon(
                onPressed: _salvando ? null : _salvar,
                icon: const Icon(Icons.save),
                label: Text(_salvando ? 'Salvando...' : 'Salvar valores'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _campoNumerico(
    String label,
    TextEditingController controller, {
    required IconData icon,
    required Color cor,
    bool inteiro = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: inteiro
          ? const TextInputType.numberWithOptions(decimal: false)
          : const TextInputType.numberWithOptions(decimal: true),
      style: Theme.of(context).textTheme.titleLarge,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: cor),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
    );
  }
}
