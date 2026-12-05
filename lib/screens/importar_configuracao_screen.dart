import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../config/unidades.dart';
import '../models/dosagem_importada.dart';
import '../models/injetora.dart';
import '../services/configuracao_text_parser.dart';
import '../services/db_service.dart';
import '../services/importar_configuracao_imagem.dart';
import '../services/sync_service.dart';
import '../widgets/seletor_opcao.dart';

class ImportarConfiguracaoScreen extends StatefulWidget {
  const ImportarConfiguracaoScreen({super.key});

  @override
  State<ImportarConfiguracaoScreen> createState() =>
      _ImportarConfiguracaoScreenState();
}

class _ImportarConfiguracaoScreenState
    extends State<ImportarConfiguracaoScreen> {
  final _imagePicker = ImagePicker();
  final _nomeModeloController = TextEditingController();
  final _fluxoController = TextEditingController();
  final _pressaoController = TextEditingController();
  final _textoController = TextEditingController();
  final _linhas = <_LinhaDosagemEditavel>[];

  List<Injetora> _injetoras = [];
  String? _injetoraId;
  Uint8List? _imagemBytes;
  String? _erroInjetoras;
  bool _carregandoInjetoras = true;
  bool _reconhecendo = false;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _adicionarLinha();
    _carregarInjetoras();
  }

  Future<void> _carregarInjetoras() async {
    try {
      final injetoras = await DbService.instance.getInjetoras();
      if (!mounted) return;
      setState(() {
        _injetoras = injetoras;
        _carregandoInjetoras = false;
      });
    } on Exception catch (erro) {
      if (!mounted) return;
      setState(() {
        _erroInjetoras = 'Não foi possível carregar as injetoras: $erro';
        _carregandoInjetoras = false;
      });
    }
  }

  Future<void> _selecionarImagem(ImageSource origem) async {
    try {
      final imagem = await _imagePicker.pickImage(
        source: origem,
        imageQuality: 90,
        maxWidth: 2400,
      );
      if (imagem == null) return;

      final bytes = await imagem.readAsBytes();
      if (!mounted) return;
      setState(() {
        _imagemBytes = bytes;
        _reconhecendo = true;
        _textoController.text = '';
      });

      final leitura = await lerConfiguracaoDaImagem(imagem.path);
      if (!mounted) return;
      setState(() {
        _imagemBytes = leitura.imagemCorrigida;
        _aplicarLeitura(leitura.configuracao);
        _reconhecendo = false;
      });

      if (leitura.configuracao.dosagens.isEmpty) {
        _mostrarMensagem(
          'Não encontrei numerações/dosagens. Corrija o texto reconhecido '
          'e toque em Reanalisar, ou preencha manualmente.',
        );
      }
    } catch (erro) {
      if (!mounted) return;
      setState(() => _reconhecendo = false);
      _mostrarMensagem('Não foi possível ler a imagem: $erro');
    }
  }

  void _aplicarLeitura(ConfiguracaoLida leitura) {
    _textoController.text = leitura.textoReconhecido;
    if (leitura.nomeModelo != null) {
      _nomeModeloController.text = leitura.nomeModelo!;
    }
    if (leitura.fluxo != null) {
      _fluxoController.text = _formatarDosagem(leitura.fluxo!);
    }
    if (leitura.pressao != null) {
      _pressaoController.text = _formatarDosagem(leitura.pressao!);
    }
    _substituirLinhas(leitura.dosagens);
  }

  void _reanalisarTexto() {
    final leitura = analisarTextoConfiguracao(_textoController.text);
    setState(() => _aplicarLeitura(leitura));
    if (leitura.dosagens.isEmpty) {
      _mostrarMensagem(
        'Ainda não encontrei numerações/dosagens nesse texto. '
        'Use uma linha por numeração, como "34 - 165".',
      );
    } else {
      _mostrarMensagem(
        '${leitura.dosagens.length} numeração(ões) encontrada(s).',
      );
    }
  }

  void _substituirLinhas(List<DosagemImportada> dosagens) {
    for (final linha in _linhas) {
      linha.dispose();
    }
    _linhas
      ..clear()
      ..addAll(
        dosagens.map(
          (dosagem) => _LinhaDosagemEditavel(
            numeracao: dosagem.numeracao,
            dosagem: _formatarDosagem(dosagem.dosagemGramas),
          ),
        ),
      );
    if (_linhas.isEmpty) _adicionarLinha();
  }

  String _formatarDosagem(double valor) {
    return valor % 1 == 0 ? valor.toStringAsFixed(0) : valor.toString();
  }

  void _adicionarLinha() {
    _linhas.add(_LinhaDosagemEditavel());
  }

  void _removerLinha(int index) {
    setState(() {
      _linhas.removeAt(index).dispose();
      if (_linhas.isEmpty) _adicionarLinha();
    });
  }

  void _mostrarMensagem(String mensagem) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensagem)));
  }

  Future<void> _salvar() async {
    final nomeModelo = _nomeModeloController.text.trim();
    final injetoraId = _injetoraId;
    if (nomeModelo.isEmpty) {
      _mostrarMensagem('Informe o nome do modelo.');
      return;
    }
    if (injetoraId == null) {
      _mostrarMensagem('Selecione uma injetora.');
      return;
    }

    double? lerPositivo(TextEditingController controller, String rotulo) {
      final texto = controller.text.trim().replaceAll(',', '.');
      if (texto.isEmpty) return null;
      final valor = double.tryParse(texto);
      if (valor == null || !valor.isFinite || valor <= 0) {
        throw FormatException('Informe um valor de $rotulo maior que zero.');
      }
      return valor;
    }

    double? fluxo;
    double? pressao;
    try {
      fluxo = lerPositivo(_fluxoController, 'fluxo');
      pressao = lerPositivo(_pressaoController, 'pressão');
    } on FormatException catch (erro) {
      _mostrarMensagem(erro.message);
      return;
    }

    final dosagens = <DosagemImportada>[];
    for (var index = 0; index < _linhas.length; index++) {
      final numeracao = _linhas[index].numeracao.text.trim();
      final valor = _linhas[index].dosagem.text.trim().replaceAll(',', '.');
      if (numeracao.isEmpty && valor.isEmpty) continue;

      final dosagem = double.tryParse(valor);
      if (numeracao.isEmpty ||
          dosagem == null ||
          !dosagem.isFinite ||
          dosagem <= 0) {
        _mostrarMensagem(
          'Confira a numeração e a dosagem da linha ${index + 1}.',
        );
        return;
      }
      dosagens.add(
        DosagemImportada(numeracao: numeracao, dosagemGramas: dosagem),
      );
    }

    if (dosagens.isEmpty) {
      _mostrarMensagem('Adicione ao menos uma numeração com dosagem.');
      return;
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar importação'),
        content: const Text(
          'O modelo será criado se ainda não existir. Se já existir, ele será '
          'reaproveitado. Numerações, dosagens, fluxo e pressão serão '
          'adicionados somente quando estiverem faltando; valores já '
          'cadastrados para esta injetora não serão alterados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Revisar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _salvando = true);
    try {
      final nomeUsuario = await DbService.instance.getNomeUsuario() ?? '';
      final resultado = await DbService.instance.importarModeloComDosagens(
        nomeModelo: nomeModelo,
        injetoraId: injetoraId,
        dosagens: dosagens,
        nomeUsuario: nomeUsuario,
        fluxo: fluxo,
        pressao: pressao,
      );
      final sincronizacao = await SyncService.instance.sincronizar(
        nomeUsuario: nomeUsuario,
      );

      if (!mounted) return;
      final partes = <String>[
        resultado.modeloCriado
            ? 'Modelo criado.'
            : 'Modelo existente reaproveitado.',
        '${resultado.numeracoesCriadas} numeração(ões) e '
            '${resultado.dosagensCriadas} dosagem(ns) adicionada(s).',
        '${resultado.dosagensExistentes} dosagem(ns) existente(s) preservada(s).',
      ];
      if (resultado.fluxoAplicado) partes.add('Fluxo adicionado.');
      if (resultado.pressaoAplicada) partes.add('Pressão adicionada.');
      final resumo = partes.join(' ');
      final statusSync = sincronizacao['sucesso'] == true
          ? ' Sincronizado com a nuvem.'
          : ' Salvo no celular; sincronização pendente.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$resumo$statusSync')));
      Navigator.pop(context, true);
    } on Exception catch (erro) {
      if (!mounted) return;
      setState(() => _salvando = false);
      _mostrarMensagem('Não foi possível salvar a importação: $erro');
    }
  }

  @override
  void dispose() {
    _nomeModeloController.dispose();
    _fluxoController.dispose();
    _pressaoController.dispose();
    _textoController.dispose();
    for (final linha in _linhas) {
      linha.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ler configuração por imagem')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Tire uma foto do caderno ou escolha uma imagem. '
              'O reconhecimento acontece neste aparelho; a imagem não é enviada.',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _reconhecendo || _salvando
                        ? null
                        : () => _selecionarImagem(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Tirar foto'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _reconhecendo || _salvando
                        ? null
                        : () => _selecionarImagem(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Escolher imagem'),
                  ),
                ),
              ],
            ),
            if (_imagemBytes != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  _imagemBytes!,
                  height: 220,
                  fit: BoxFit.contain,
                ),
              ),
            ],
            if (_reconhecendo) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
              const Center(
                child: Text(
                  'Lendo texto no aparelho...\n'
                  'Testando as quatro orientações da foto.',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 20),
            TextField(
              controller: _nomeModeloController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nome do modelo',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _fluxoController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Fluxo (${Unidades.fluxo})',
                      hintText: 'Opcional',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _pressaoController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Pressão (${Unidades.pressao})',
                      hintText: 'Opcional',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_carregandoInjetoras)
              const Center(child: CircularProgressIndicator())
            else if (_erroInjetoras != null)
              Text(
                _erroInjetoras!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else if (_injetoras.isEmpty)
              const Text('Cadastre uma injetora antes de importar.')
            else
              SeletorOpcao<String>(
                rotulo: 'Injetora',
                valor: _injetoraId ?? '',
                icone: Icons.precision_manufacturing_outlined,
                tituloLista: 'Escolha a injetora',
                habilitado: !_salvando,
                opcoes: _injetoras
                    .where((injetora) => injetora.id != null)
                    .map(
                      (injetora) => OpcaoSeletor(
                        valor: injetora.id!,
                        texto: injetora.nome,
                        icone: Icons.precision_manufacturing_outlined,
                      ),
                    )
                    .toList(),
                onChanged: (valor) => setState(() => _injetoraId = valor),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Numerações e dosagens',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: _salvando ? null : () => setState(_adicionarLinha),
                  icon: const Icon(Icons.add),
                  label: const Text('Adicionar'),
                ),
              ],
            ),
            for (var index = 0; index < _linhas.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _linhas[index].numeracao,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Numeração',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _linhas[index].dosagem,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Dosagem (g)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remover numeração',
                      onPressed: _salvando ? null : () => _removerLinha(index),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Texto reconhecido (revisar)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: _reconhecendo || _salvando
                      ? null
                      : _reanalisarTexto,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Reanalisar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _textoController,
              minLines: 3,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                hintText:
                    'O texto da foto aparece aqui. Você pode corrigir ou '
                    'colar o conteúdo do caderno e tocar em Reanalisar.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed:
                  _salvando ||
                      _reconhecendo ||
                      _carregandoInjetoras ||
                      _injetoras.isEmpty
                  ? null
                  : _salvar,
              icon: _salvando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save),
              label: Text(
                _salvando ? 'Salvando...' : 'Criar modelo e dosagens',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LinhaDosagemEditavel {
  final TextEditingController numeracao;
  final TextEditingController dosagem;

  _LinhaDosagemEditavel({String numeracao = '', String dosagem = ''})
    : numeracao = TextEditingController(text: numeracao),
      dosagem = TextEditingController(text: dosagem);

  void dispose() {
    numeracao.dispose();
    dosagem.dispose();
  }
}
