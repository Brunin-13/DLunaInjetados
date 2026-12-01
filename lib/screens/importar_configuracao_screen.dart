import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/dosagem_importada.dart';
import '../models/injetora.dart';
import '../services/configuracao_text_parser.dart';
import '../services/db_service.dart';
import '../services/leitor_ocr.dart';
import '../services/sync_service.dart';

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
  final _linhas = <_LinhaDosagemEditavel>[];

  List<Injetora> _injetoras = [];
  String? _injetoraId;
  Uint8List? _imagemBytes;
  String _textoReconhecido = '';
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
        _textoReconhecido = '';
      });

      final texto = await reconhecerTextoDaImagem(imagem.path);
      final leitura = analisarTextoConfiguracao(texto);
      if (!mounted) return;
      setState(() {
        _textoReconhecido = texto;
        if (leitura.nomeModelo != null) {
          _nomeModeloController.text = leitura.nomeModelo!;
        }
        _substituirLinhas(leitura.dosagens);
        _reconhecendo = false;
      });

      if (texto.trim().isEmpty) {
        _mostrarMensagem(
          'Não encontrei texto. Tente uma foto mais nítida e bem iluminada.',
        );
      }
    } on Exception catch (erro) {
      if (!mounted) return;
      setState(() => _reconhecendo = false);
      _mostrarMensagem('Não foi possível ler a imagem: $erro');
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
          'O modelo será criado se ainda não existir. Numerações e dosagens '
          'serão adicionadas somente quando estiverem faltando; valores já '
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
      );
      final sincronizacao = await SyncService.instance.sincronizar(
        nomeUsuario: nomeUsuario,
      );

      if (!mounted) return;
      final resumo =
          '${resultado.numeracoesCriadas} numeração(ões) e '
          '${resultado.dosagensCriadas} dosagem(ns) adicionada(s). '
          '${resultado.dosagensExistentes} dosagem(ns) existente(s) preservada(s).';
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
              const Center(child: Text('Lendo texto no aparelho...')),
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
              DropdownButtonFormField<String>(
                initialValue: _injetoraId,
                decoration: const InputDecoration(
                  labelText: 'Injetora',
                  border: OutlineInputBorder(),
                ),
                items: _injetoras
                    .where((injetora) => injetora.id != null)
                    .map(
                      (injetora) => DropdownMenuItem(
                        value: injetora.id!,
                        child: Text(injetora.nome),
                      ),
                    )
                    .toList(),
                onChanged: _salvando
                    ? null
                    : (valor) => setState(() => _injetoraId = valor),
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
            if (_textoReconhecido.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Texto reconhecido (revisar)'),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SelectableText(_textoReconhecido),
                  ),
                ],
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
