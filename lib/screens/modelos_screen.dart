import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import '../services/db_service.dart';
import '../services/recarga_por_aba.dart';
import '../models/modelo_sapato.dart';
import '../utils/haptics.dart';
import '../utils/exclusao.dart';
import '../widgets/esqueleto.dart';
import '../widgets/estado_vazio.dart';
import '../widgets/mensagem_confirmacao.dart';
import 'calcados_do_modelo_screen.dart';
import 'cadastro_modelo_screen.dart';
import 'importar_configuracao_screen.dart';

class ModelosScreen extends StatefulWidget {
  const ModelosScreen({super.key});

  @override
  State<ModelosScreen> createState() => _ModelosScreenState();
}

class _ModelosScreenState extends State<ModelosScreen>
    with RecargaAoFicarVisivel<ModelosScreen> {
  List<ModeloSapato> _modelos = [];
  bool _carregando = true;
  String _busca = '';
  String? _msgSucesso;
  Timer? _debounceBusca;
  int _consultaAtual = 0;
  bool get _suportaImportacaoPorImagem =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  int get indiceAba => 3;

  @override
  Future<void> recarregar() => _carregar();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _debounceBusca?.cancel();
    super.dispose();
  }

  void _buscarComEspera(String valor) {
    setState(() => _busca = valor);
    _debounceBusca?.cancel();
    _debounceBusca = Timer(const Duration(milliseconds: 300), _carregar);
  }

  Future<void> _carregar() async {
    final consulta = ++_consultaAtual;
    final lista = await DbService.instance.getModelos(busca: _busca);
    if (!mounted || consulta != _consultaAtual) return;
    setState(() {
      _modelos = lista;
      _carregando = false;
    });
  }

  Future<void> _excluirModelo(ModeloSapato modelo) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'modelos_sapato',
      id: modelo.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir modelo'),
        content: Text(
          'Tem certeza que deseja excluir "${modelo.nome}"?\n\nTodas as dosagens vinculadas também serão removidas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await Haptico.medio();
      await DbService.instance.excluirModelo(modelo.id!);
      _carregar();
      setState(() => _msgSucesso = 'Modelo excluído');
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _msgSucesso = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (_msgSucesso != null) MensagemConfirmacao(mensagem: _msgSucesso!),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Modelos de calçado',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Organize referências e numerações',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Chip(
                avatar: const Icon(Icons.checkroom_rounded, size: 17),
                label: Text('${_modelos.length}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: TextField(
            onChanged: _buscarComEspera,
            style: Theme.of(context).textTheme.titleLarge,
            decoration: InputDecoration(
              labelText: 'Buscar modelo por nome ou código',
              hintText: 'Ex: Tênis 42 ou ABC-123',
              prefixIcon: const Icon(Icons.search_rounded),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 18,
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        if (_suportaImportacaoPorImagem)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final importado = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ImportarConfiguracaoScreen(),
                    ),
                  );
                  if (importado == true && mounted) {
                    await _carregar();
                  }
                },
                icon: const Icon(Icons.document_scanner),
                label: const Text('Ler caderno ou imagem'),
              ),
            ),
          ),
        Expanded(
          child: _carregando
              ? const EsqueletoLista()
              : _modelos.isEmpty
              ? EstadoVazio(
                  icone: _busca.isEmpty
                      ? Icons.checkroom_rounded
                      : Icons.search_off_rounded,
                  titulo: _busca.isEmpty
                      ? 'Nenhum modelo cadastrado'
                      : 'Nenhum modelo encontrado',
                  mensagem: _busca.isEmpty
                      ? 'Cadastre um modelo de calçado para vincular às '
                            'máquinas e numerações.'
                      : 'Nada corresponde a "${_busca.trim()}". Tente outro '
                            'nome ou código.',
                  rotuloAcao: _busca.isEmpty
                      ? 'Adicionar modelo'
                      : 'Limpar busca',
                  iconeAcao: _busca.isEmpty
                      ? Icons.add_rounded
                      : Icons.close_rounded,
                  onAcao: () async {
                    if (_busca.isNotEmpty) {
                      setState(() => _busca = '');
                      await _carregar();
                      return;
                    }
                    final salvou = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CadastroModeloScreen(),
                      ),
                    );
                    if (salvou == true) await _carregar();
                  },
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                  itemCount: _modelos.length,
                  itemBuilder: (context, index) {
                    final mod = _modelos[index];
                    final cores = Theme.of(context).colorScheme;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: cores.secondaryContainer,
                          foregroundColor: cores.onSecondaryContainer,
                          child: const Icon(Icons.checkroom_rounded),
                        ),
                        title: Text(
                          mod.nome,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (mod.paresPorHora != null &&
                                mod.paresPorHora!.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.speed_rounded,
                                      size: 16,
                                      color: cores.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        '${mod.paresPorHora!.trim()} pares/hora',
                                        style: TextStyle(
                                          color: cores.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (mod.codigo != null && mod.codigo!.isNotEmpty)
                              Text('Código: ${mod.codigo}'),
                            if (mod.cor != null && mod.cor!.isNotEmpty)
                              Text('Cor: ${mod.cor}'),
                          ],
                        ),
                        trailing: IconButton(
                          tooltip: 'Excluir ${mod.nome}',
                          icon: Icon(Icons.delete_rounded, color: cores.error),
                          onPressed: () => _excluirModelo(mod),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CalcadosDoModeloScreen(modelo: mod),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
