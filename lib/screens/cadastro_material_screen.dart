import 'package:material_ui/material_ui.dart';
import '../models/material_modelo.dart';
import '../models/modelo_sapato.dart';
import '../services/db_service.dart';
import '../utils/haptics.dart';
import '../widgets/secao_formulario.dart';
import '../widgets/seletor_opcao.dart';

class CadastroMaterialScreen extends StatefulWidget {
  final MaterialModelo? material;
  final String? modeloIdInicial;

  const CadastroMaterialScreen({
    super.key,
    this.material,
    this.modeloIdInicial,
  });

  @override
  State<CadastroMaterialScreen> createState() => _CadastroMaterialScreenState();
}

class _CadastroMaterialScreenState extends State<CadastroMaterialScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tituloController = TextEditingController();
  final _numeracaoController = TextEditingController();
  final _densidadeController = TextEditingController();
  final _volumeController = TextEditingController();
  final _pesoController = TextEditingController();
  List<ModeloSapato> _modelos = [];
  String? _modeloSelecionado;
  bool _carregando = true;
  bool _salvando = false;
  Object? _erro;

  @override
  void initState() {
    super.initState();
    final material = widget.material;
    if (material != null) {
      _tituloController.text = material.titulo;
      _numeracaoController.text = material.numeracao ?? '';
      _densidadeController.text = material.densidadeGcm3.toString();
      _volumeController.text = material.volumeCm3.toString();
      _pesoController.text = material.pesoGramas.toString();
      _modeloSelecionado = material.modeloId;
    } else {
      _modeloSelecionado = widget.modeloIdInicial;
    }
    _carregarModelos();
  }

  @override
  void dispose() {
    _tituloController.dispose();
    _numeracaoController.dispose();
    _densidadeController.dispose();
    _volumeController.dispose();
    _pesoController.dispose();
    super.dispose();
  }

  Future<void> _carregarModelos() async {
    try {
      final modelos = await DbService.instance.getModelos();
      if (!mounted) return;
      setState(() {
        _modelos = modelos;
        if (!_modelos.any((modelo) => modelo.id == _modeloSelecionado)) {
          _modeloSelecionado = modelos.isEmpty ? null : modelos.first.id;
        }
        _carregando = false;
        _erro = null;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = erro;
      });
    }
  }

  double? _lerNumero(TextEditingController controller) {
    return double.tryParse(controller.text.trim().replaceAll(',', '.'));
  }

  String? _validarNumeroPositivo(String? valor, String nome) {
    final numero = double.tryParse((valor ?? '').trim().replaceAll(',', '.'));
    if (numero == null) return 'Informe $nome';
    if (!numero.isFinite || numero <= 0) return 'Use um número maior que zero';
    return null;
  }

  Future<void> _salvar() async {
    if (_modeloSelecionado == null) {
      _mostrarErro('Selecione o modelo deste material.');
      await Haptico.medio();
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      await Haptico.medio();
      return;
    }

    final titulo = _tituloController.text.trim();
    final numeracao = _numeracaoController.text.trim();
    final densidade = _lerNumero(_densidadeController);
    final volume = _lerNumero(_volumeController);
    final peso = _lerNumero(_pesoController);

    if (densidade == null ||
        !densidade.isFinite ||
        densidade <= 0 ||
        volume == null ||
        !volume.isFinite ||
        volume <= 0 ||
        peso == null ||
        !peso.isFinite ||
        peso <= 0) {
      _mostrarErro('Informe densidade, volume e peso como números positivos.');
      await Haptico.medio();
      return;
    }

    setState(() => _salvando = true);
    try {
      final material = MaterialModelo(
        id: widget.material?.id,
        modeloId: _modeloSelecionado!,
        titulo: titulo,
        numeracao: numeracao.isEmpty ? null : numeracao,
        densidadeGcm3: densidade,
        volumeCm3: volume,
        pesoGramas: peso,
        criadoEm: widget.material?.criadoEm,
        atualizadoEm: DateTime.now(),
      );
      late final String id;
      if (widget.material == null) {
        id = await DbService.instance.inserirMaterial(material);
      } else {
        await DbService.instance.atualizarMaterial(material);
        id = widget.material!.id!;
      }
      final modeloNome = _modelos
          .where((modelo) => modelo.id == _modeloSelecionado)
          .map((modelo) => modelo.nome)
          .first;
      await DbService.instance.adicionarHistorico(
        tipo: 'material',
        tabela: 'materiais',
        registroId: id,
        campo: widget.material == null ? 'criacao' : 'atualizacao',
        valorAntigo: widget.material?.titulo,
        valorNovo:
            '$titulo · '
            '${numeracao.isEmpty ? '' : 'Numeração: $numeracao · '}'
            'Densidade: $densidade g/cm³ · Volume: $volume cm³ · '
            'Peso: $peso g',
        contexto: '$modeloNome · $titulo',
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
      await Haptico.leve();
      if (mounted) Navigator.pop(context, true);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _salvando = false);
      _mostrarErro('Não foi possível salvar o material: $erro');
    }
  }

  void _mostrarErro(String mensagem) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensagem)));
  }

  Widget _campoNumero({
    required String label,
    required TextEditingController controller,
    required IconData icone,
    required String sufixo,
    required String nomeValidacao,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icone),
        suffixText: sufixo,
      ),
      validator: (valor) => _validarNumeroPositivo(valor, nomeValidacao),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.material == null ? 'Adicionar material' : 'Editar material',
        ),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erro != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Erro ao carregar modelos: $_erro'),
              ),
            )
          : _modelos.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Cadastre um modelo de calçado antes de adicionar materiais.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SecaoFormulario(
                      titulo: 'Material',
                      icone: Icons.science_outlined,
                      descricao: 'A qual modelo este material pertence.',
                      filhos: [
                        SeletorOpcao<String>(
                          rotulo: 'Modelo de calçado *',
                          valor: _modeloSelecionado!,
                          icone: Icons.checkroom_outlined,
                          tituloLista: 'Escolha o modelo',
                          habilitado: !_salvando,
                          opcoes: _modelos
                              .map(
                                (modelo) => OpcaoSeletor(
                                  valor: modelo.id!,
                                  texto: modelo.nome,
                                  icone: Icons.checkroom_outlined,
                                ),
                              )
                              .toList(),
                          onChanged: (valor) =>
                              setState(() => _modeloSelecionado = valor),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _tituloController,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Material (título) *',
                            hintText: 'Ex.: EVA, PVC, borracha',
                            prefixIcon: Icon(Icons.label_outline),
                          ),
                          validator: (valor) {
                            if (valor == null || valor.trim().isEmpty) {
                              return 'Informe o título do material';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _numeracaoController,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Numeração (opcional)',
                            hintText: 'Ex.: 37',
                            prefixIcon: Icon(Icons.straighten_outlined),
                          ),
                        ),
                      ],
                    ),
                    SecaoFormulario(
                      titulo: 'Medidas',
                      icone: Icons.straighten_rounded,
                      descricao: 'Usadas no cálculo de consumo de material.',
                      filhos: [
                        _campoNumero(
                          label: 'Densidade *',
                          controller: _densidadeController,
                          icone: Icons.density_medium,
                          sufixo: 'g/cm³',
                          nomeValidacao: 'a densidade',
                        ),
                        const SizedBox(height: 14),
                        _campoNumero(
                          label: 'Volume *',
                          controller: _volumeController,
                          icone: Icons.view_in_ar_outlined,
                          sufixo: 'cm³',
                          nomeValidacao: 'o volume',
                        ),
                        const SizedBox(height: 14),
                        _campoNumero(
                          label: 'Peso *',
                          controller: _pesoController,
                          icone: Icons.scale_outlined,
                          sufixo: 'g',
                          nomeValidacao: 'o peso',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      bottomNavigationBar: _carregando || _modelos.isEmpty
          ? null
          : SafeArea(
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
                label: Text(_salvando ? 'Salvando...' : 'Salvar material'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ),
    );
  }
}
