import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../config/unidades.dart';
import '../models/dosagem_importada.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../services/configuracao_text_parser.dart';
import '../services/db_service.dart';
import '../services/importar_configuracao_imagem.dart';
import '../services/sync_service.dart';
import '../utils/configuracao_geral_campos.dart';
import '../utils/numeracoes_faltando.dart';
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
  List<ModeloSapato> _modelos = [];
  String? _modeloId;
  Uint8List? _imagemBytes;
  String? _erroInjetoras;
  String? _avisoModelos;
  bool _carregandoInjetoras = true;
  bool _reconhecendo = false;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _adicionarLinha();
    _carregarInjetoras();
    _carregarModelos();
  }

  Future<void> _carregarModelos() async {
    try {
      final modelos = await DbService.instance.getModelos();
      if (!mounted) return;
      setState(() => _modelos = modelos);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _avisoModelos =
            'Não foi possível listar os modelos existentes. A importação '
            'vai criar um modelo novo.';
      });
    }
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
    String? caminhoFoto;
    try {
      final imagem = await _imagePicker.pickImage(
        source: origem,
        imageQuality: 90,
        maxWidth: 2400,
      );
      if (imagem == null) return;
      caminhoFoto = imagem.path;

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
      await _ajustarModeloReconhecido();

      if (leitura.configuracao.dosagens.isEmpty) {
        _mostrarMensagem(
          'Não encontrei numerações/dosagens. Corrija o texto reconhecido '
          'e toque em Reanalisar, ou preencha manualmente.',
        );
      } else if (leitura.configuracao.dosagens.length < 3) {
        _mostrarMensagem(
          'Reconheci só ${leitura.configuracao.dosagens.length} numeração(ões). '
          'Confira o texto, complete o que faltar e toque em Reanalisar.',
        );
      } else if (_modeloId == null &&
          _nomeModeloController.text.trim().isEmpty) {
        _mostrarMensagem(
          'Não identifiquei o modelo. Digite o nome antes de salvar.',
        );
      }
    } catch (erro) {
      if (!mounted) return;
      setState(() => _reconhecendo = false);
      _mostrarMensagem('Não foi possível ler a imagem: $erro');
    } finally {
      await _apagarFoto(caminhoFoto);
    }
  }

  /// Apaga a foto do caderno assim que a leitura termina.
  ///
  /// O plugin grava a imagem escolhida em uma pasta temporária, e o sistema só
  /// a limpa quando quiser. Como a foto pode mostrar produção e anotações da
  /// fábrica, ela não fica esperando essa hora: os bytes exibidos na tela já
  /// estão na memória.
  Future<void> _apagarFoto(String? caminho) async {
    if (caminho == null) return;
    try {
      final arquivo = File(caminho);
      if (await arquivo.exists()) await arquivo.delete();
    } catch (_) {
      // Se não der para apagar agora, a limpeza do cache cobre depois.
    }
  }

  void _aplicarLeitura(ConfiguracaoLida leitura) {
    _textoController.text = leitura.textoReconhecido;
    if (leitura.nomeModelo != null) {
      _nomeModeloController.text = leitura.nomeModelo!;
      _vincularModeloPeloNome(leitura.nomeModelo);
    }
    if (leitura.fluxo != null) {
      _fluxoController.text = _formatarDosagem(leitura.fluxo!);
    }
    if (leitura.pressao != null) {
      _pressaoController.text = _formatarDosagem(leitura.pressao!);
    }
    _substituirLinhas(leitura.dosagens);
  }

  /// Se o nome lido for igual ao de um modelo já cadastrado (por exemplo
  /// "2025"), seleciona esse modelo para as dosagens caírem na configuração
  /// dele em vez de criar outro.
  void _vincularModeloPeloNome(String? nome) {
    if (nome == null || nome.trim().isEmpty || _modelos.isEmpty) return;
    final chave = normalizarNomeParametro(nome);
    if (chave.isEmpty) return;
    for (final modelo in _modelos) {
      if (modelo.id == null) continue;
      final nomeModelo = normalizarNomeParametro(modelo.nome);
      final codigoModelo = modelo.codigo == null
          ? ''
          : normalizarNomeParametro(modelo.codigo!);
      if (nomeModelo == chave ||
          (codigoModelo.isNotEmpty && codigoModelo == chave)) {
        _modeloId = modelo.id;
        _nomeModeloController.text = modelo.nome;
        return;
      }
    }
  }

  /// Depois de reconhecer um modelo existente, escolhe a injetora dele quando
  /// houver apenas uma vinculada, para o usuário não precisar procurar.
  Future<void> _ajustarModeloReconhecido() async {
    final modeloId = _modeloId;
    if (modeloId == null) return;
    ModeloSapato? modelo;
    for (final item in _modelos) {
      if (item.id == modeloId) {
        modelo = item;
        break;
      }
    }
    if (modelo == null) return;

    final injetoras = await DbService.instance.getInjetorasDoModelo(modeloId);
    if (!mounted) return;
    if (injetoras.length == 1 && _injetoraId == null) {
      setState(() => _injetoraId = injetoras.single.id);
    }
    _mostrarMensagem(
      'Modelo "${modelo.nome}" reconhecido. As dosagens vão para a '
      'configuração dele.',
    );
  }

  Future<void> _selecionarModelo(String valor) async {
    if (valor.isEmpty) {
      setState(() => _modeloId = null);
      return;
    }
    ModeloSapato? escolhido;
    for (final modelo in _modelos) {
      if (modelo.id == valor) {
        escolhido = modelo;
        break;
      }
    }
    if (escolhido == null) return;
    final modeloEscolhido = escolhido;
    setState(() {
      _modeloId = modeloEscolhido.id;
      _nomeModeloController.text = modeloEscolhido.nome;
    });
    await _ajustarModeloReconhecido();
  }

  Future<void> _reanalisarTexto() async {
    final leitura = analisarTextoConfiguracao(_textoController.text);
    setState(() => _aplicarLeitura(leitura));
    await _ajustarModeloReconhecido();
    if (leitura.dosagens.isEmpty) {
      _mostrarMensagem(
        'Ainda não encontrei numerações/dosagens nesse texto. '
        'Use uma linha por numeração, como "34 - 165".',
      );
    } else if (_modeloId == null) {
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

  void _abrirImagemAmpliada() {
    final bytes = _imagemBytes;
    if (bytes == null) return;
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _FotoAmpliadaScreen(imagem: bytes)),
    );
  }

  Future<void> _salvar() async {
    final nomeModelo = _nomeModeloController.text.trim();
    final injetoraId = _injetoraId;
    final modeloId = _modeloId;
    if (modeloId == null && nomeModelo.isEmpty) {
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

    final faltando = numeracoesFaltando(
      dosagens.map((dosagem) => dosagem.numeracao),
    );
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) {
        final cores = Theme.of(context).colorScheme;
        return AlertDialog(
          title: const Text('Confirmar importação'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                modeloId == null
                    ? 'O modelo será criado. Numerações, dosagens, fluxo e '
                          'pressão serão adicionados somente quando estiverem '
                          'faltando; valores já cadastrados para esta injetora '
                          'não serão alterados.'
                    : 'As dosagens serão salvas no modelo já cadastrado. '
                          'Numerações, dosagens, fluxo e pressão serão '
                          'adicionados somente quando estiverem faltando; '
                          'valores já cadastrados para esta injetora não serão '
                          'alterados.',
              ),
              if (faltando.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cores.errorContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: cores.onErrorContainer,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Não apareceram as numerações '
                          '${faltando.join(', ')}. Confira o texto '
                          'reconhecido antes de salvar.',
                          style: TextStyle(color: cores.onErrorContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(faltando.isEmpty ? 'Revisar' : 'Corrigir'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(faltando.isEmpty ? 'Confirmar' : 'Salvar mesmo'),
            ),
          ],
        );
      },
    );
    if (confirmar != true || !mounted) return;

    setState(() => _salvando = true);
    try {
      final nomeUsuario = await DbService.instance.getNomeUsuario() ?? '';
      final resultado = await DbService.instance.importarModeloComDosagens(
        nomeModelo: nomeModelo,
        injetoraId: injetoraId,
        modeloId: modeloId,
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
              'Tire uma foto do caderno ou escolha uma imagem. Deixe a folha '
              'inteira no quadro, bem iluminada e sem sombra. O reconhecimento '
              'acontece neste aparelho; a imagem não é enviada. Se o modelo já '
              'existir (por exemplo, 2025), as dosagens entram na configuração '
              'dele.',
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
              GestureDetector(
                onTap: _abrirImagemAmpliada,
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        _imagemBytes!,
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.contain,
                      ),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.zoom_in_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Toque para ampliar',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_reconhecendo) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
              const Center(
                child: Text(
                  'Lendo texto no aparelho...\n'
                  'Testando orientações e contraste da foto.',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (_avisoModelos != null) ...[
              Text(
                _avisoModelos!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            if (_modelos.isNotEmpty) ...[
              SeletorOpcao<String>(
                rotulo: 'Salvar em',
                valor: _modeloId ?? '',
                icone: Icons.directions_walk_rounded,
                tituloLista: 'Onde salvar esta configuração',
                habilitado: !_salvando,
                opcoes: [
                  const OpcaoSeletor(
                    valor: '',
                    texto: 'Criar um modelo novo',
                    icone: Icons.add_rounded,
                  ),
                  ..._modelos
                      .where((modelo) => modelo.id != null)
                      .map(
                        (modelo) => OpcaoSeletor(
                          valor: modelo.id!,
                          texto: modelo.nome,
                          icone: Icons.directions_walk_rounded,
                        ),
                      ),
                ],
                onChanged: _selecionarModelo,
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _nomeModeloController,
              readOnly: _modeloId != null,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Nome do modelo',
                helperText: _modeloId == null
                    ? 'Se já existir um modelo com este nome, ele será reaproveitado.'
                    : 'Salvando no modelo selecionado acima.',
                border: const OutlineInputBorder(),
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
                _salvando
                    ? 'Salvando...'
                    : _modeloId == null
                    ? 'Criar modelo e dosagens'
                    : 'Salvar no modelo',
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

/// Foto em tela cheia, com zoom por dois dedos, para conferir a tabela
/// enquanto revisa o texto reconhecido.
class _FotoAmpliadaScreen extends StatelessWidget {
  final Uint8List imagem;

  const _FotoAmpliadaScreen({required this.imagem});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Foto da configuração'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 6,
                boundaryMargin: const EdgeInsets.all(48),
                child: Center(child: Image.memory(imagem)),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Use dois dedos para ampliar e arraste para mover.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
