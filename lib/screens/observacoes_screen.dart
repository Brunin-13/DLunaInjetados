import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/observacao.dart';
import '../services/db_service.dart';
import '../services/identidade_usuario.dart';
import '../services/papeis_service.dart';
import '../services/recarga_por_aba.dart';
import '../services/sync_service.dart';
import '../utils/haptics.dart';
import '../utils/exclusao.dart';
import '../widgets/desfazer_snackbar.dart';
import '../widgets/esqueleto.dart';
import '../widgets/estado_vazio.dart';
import '../widgets/seletor_tag_observacao.dart';

/// Anotações da equipe. Cada anotação recebe uma tag escolhida na lista
/// de [Observacao.tags] para facilitar a organização.
class ObservacoesScreen extends StatefulWidget {
  const ObservacoesScreen({super.key});

  @override
  State<ObservacoesScreen> createState() => ObservacoesScreenState();
}

class ObservacoesScreenState extends State<ObservacoesScreen>
    with RecargaAoFicarVisivel<ObservacoesScreen> {
  List<Observacao> _observacoes = [];
  bool _carregando = true;
  String _tagFiltro = 'Todas';
  String _busca = '';
  String _usuario = '';
  String _nomeUsuario = '';
  Object? _erro;
  Timer? _debounceBusca;
  int _consultaAtual = 0;

  @override
  int get indiceAba => 7;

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

  List<String> _tagsRecentes() {
    final vistas = <String>{};
    final recentes = <String>[];
    // _observacoes já vem ordenada por criado_em DESC (mais recentes primeiro).
    for (final obs in _observacoes) {
      if (vistas.add(obs.tag)) recentes.add(obs.tag);
    }
    return recentes;
  }

  Future<void> _carregar() async {
    final consulta = ++_consultaAtual;
    try {
      if (_usuario.isEmpty) {
        _usuario = await IdentidadeUsuario.obter();
        _nomeUsuario = await DbService.instance.getNomeUsuario() ?? '';
      }
      final lista = await DbService.instance.getObservacoes(
        tag: _tagFiltro == 'Todas' ? null : _tagFiltro,
        busca: _busca,
      );
      if (!mounted || consulta != _consultaAtual) return;
      setState(() {
        _observacoes = lista;
        _carregando = false;
        _erro = null;
      });
    } catch (erro) {
      if (!mounted || consulta != _consultaAtual) return;
      setState(() {
        _erro = erro;
        _carregando = false;
      });
    }
  }

  /// Abre o formulário de uma nova observação. Também é chamado pelo atalho
  /// "Nova observação" do menu de acesso rápido.
  Future<void> abrirNovaObservacao() async {
    await _abrirFormulario();
  }

  Future<void> _abrirFormulario({Observacao? observacao}) async {
    final recentes = _tagsRecentes();
    final dados = await showModalBottomSheet<_DadosObservacao>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FormularioObservacao(
        observacao: observacao,
        tagsRecentes: recentes,
      ),
    );
    if (dados == null || !mounted) return;

    try {
      final nome = await DbService.instance.getNomeUsuario() ?? '';
      if (observacao == null) {
        await DbService.instance.inserirObservacao(
          Observacao(
            texto: dados.texto,
            tag: dados.tag,
            nomeUsuario: nome,
            fixado: dados.fixado,
            concluido: dados.concluido,
            cor: dados.cor,
          ),
        );
      } else {
        await DbService.instance.atualizarObservacao(
          observacao.copyWith(
            texto: dados.texto,
            tag: dados.tag,
            nomeUsuario: nome.isEmpty ? observacao.nomeUsuario : nome,
            fixado: dados.fixado,
            concluido: dados.concluido,
            cor: dados.cor,
            limparCor: dados.cor == null,
          ),
        );
      }
      await _carregar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Observação salva no aparelho.')),
      );
      unawaited(_sincronizarEmBackground());
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível salvar a observação: $erro')),
      );
    }
  }

  Future<void> _abrirDetalhe(Observacao observacao) async {
    final mudou = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _PaginaDetalheObservacao(observacaoId: observacao.id!),
      ),
    );
    if (mudou == true && mounted) {
      await _carregar();
    }
  }

  Future<void> _alternarFixado(Observacao observacao) async {
    try {
      await DbService.instance.atualizarObservacao(
        observacao.copyWith(fixado: !observacao.fixado),
      );
      await _carregar();
      unawaited(_sincronizarEmBackground());
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar: $erro')),
      );
    }
  }

  Future<void> _alternarConcluido(Observacao observacao) async {
    try {
      await DbService.instance.atualizarObservacao(
        observacao.copyWith(concluido: !observacao.concluido),
      );
      await _carregar();
      unawaited(_sincronizarEmBackground());
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar: $erro')),
      );
    }
  }

  Future<void> _excluir(Observacao observacao) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'observacoes',
      id: observacao.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar observação'),
        content: const Text('Deseja apagar esta anotação?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    try {
      await Haptico.medio();
      await DbService.instance.excluirObservacao(observacao.id!);
      await _carregar();
      if (!mounted) return;
      mostrarSnackComDesfazer(
        context,
        mensagem: 'Anotação apagada.',
        onDesfazer: () async {
          await DbService.instance.restaurarObservacao(observacao.id!);
          await _carregar();
          unawaited(_sincronizarEmBackground());
        },
      );
      unawaited(_sincronizarEmBackground());
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Não foi possível apagar: $erro')));
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;
      final resultado = await SyncService.instance.sincronizar(
        nomeUsuario: nome,
      );
      if (mounted && resultado['sucesso'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Salvo no aparelho; sincronização pendente: '
              '${resultado['mensagem']}',
            ),
          ),
        );
      }
    } catch (_) {
      // O recado já está salvo no aparelho; a próxima sincronização tenta de novo.
    }
  }

  /// Registra ou alterna um voto 👍 / 👎 em uma anotação e atualiza a lista.
  Future<void> _votar(Observacao observacao, {required bool positivo}) async {
    if (observacao.id == null) return;
    try {
      final usuario = _usuario.isEmpty
          ? await IdentidadeUsuario.obter()
          : _usuario;
      await DbService.instance.votarObservacao(
        id: observacao.id!,
        usuario: usuario,
        positivo: positivo,
        legacyUsuario: _nomeUsuario,
      );
      unawaited(Haptico.selecao());
      await _carregar();
      unawaited(_sincronizarEmBackground());
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível registrar o voto: $erro')),
      );
    }
  }

  Color _corTag(BuildContext context, String tag) {
    switch (tag) {
      case 'Urgente':
        return Colors.red;
      case 'Produção':
        return Colors.blue;
      case 'Qualidade':
        return Colors.green;
      case 'Manutenção':
        return Colors.orange;
      case 'Segurança':
        return Colors.purple;
      case 'Ideia':
        return Colors.teal;
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  IconData _iconeTag(String tag) {
    switch (tag) {
      case 'Urgente':
        return Icons.priority_high_rounded;
      case 'Produção':
        return Icons.precision_manufacturing_outlined;
      case 'Qualidade':
        return Icons.verified_outlined;
      case 'Manutenção':
        return Icons.build_outlined;
      case 'Segurança':
        return Icons.health_and_safety_outlined;
      case 'Ideia':
        return Icons.lightbulb_outline;
      default:
        return Icons.sticky_note_2_outlined;
    }
  }

  Color? _corPersonalizada(BuildContext context, String? cor) {
    switch (cor) {
      case 'vermelho':
        return Colors.red;
      case 'azul':
        return Colors.blue;
      case 'verde':
        return Colors.green;
      case 'amarelo':
        return Colors.amber;
      case 'roxo':
        return Colors.purple;
      case 'laranja':
        return Colors.orange;
      case 'teal':
        return Colors.teal;
      default:
        return null;
    }
  }

  String _formatarData(DateTime data) {
    return DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(data);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Anotações',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Anote avisos e recados para a equipe',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: cores.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Chip(
                avatar: const Icon(Icons.sticky_note_2_outlined, size: 17),
                label: Text('${_observacoes.length}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        if (_nomeUsuario.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Card(
              color: cores.secondaryContainer,
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.person_off_outlined,
                      color: cores.onSecondaryContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Seu nome está vazio. Peça ao administrador para '
                        'ajustar no banco de dados.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cores.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            onChanged: _buscarComEspera,
            decoration: const InputDecoration(
              labelText: 'Buscar observação',
              hintText: 'Palavra ou nome do colega',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              for (final tag in ['Todas', ...Observacao.tags])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(tag),
                    selected: _tagFiltro == tag,
                    onSelected: (selecionada) {
                      if (!selecionada) return;
                      setState(() => _tagFiltro = tag);
                      _carregar();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _carregando
              ? const EsqueletoLista()
              : _erro != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 48),
                        const SizedBox(height: 12),
                        const Text('Não foi possível carregar as anotações.'),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () {
                            setState(() => _carregando = true);
                            _carregar();
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Tentar novamente'),
                        ),
                      ],
                    ),
                  ),
                )
              : _observacoes.isEmpty
              ? EstadoVazio(
                  icone: Icons.sticky_note_2_outlined,
                  titulo: _busca.isEmpty && _tagFiltro == 'Todas'
                      ? 'Nenhuma anotação ainda'
                      : 'Nenhuma anotação encontrada',
                  mensagem: _busca.isEmpty && _tagFiltro == 'Todas'
                      ? 'Use o botão "Nova anotação" para escrever o primeiro '
                            'recado da equipe.'
                      : 'Tente limpar a busca ou escolher outra tag.',
                  rotuloAcao: _busca.isEmpty && _tagFiltro == 'Todas'
                      ? 'Nova anotação'
                      : null,
                  iconeAcao: Icons.edit_note_rounded,
                  onAcao: _busca.isEmpty && _tagFiltro == 'Todas'
                      ? abrirNovaObservacao
                      : null,
                )
              : RefreshIndicator(
                  onRefresh: _carregar,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: _observacoes.length,
                    itemBuilder: (context, index) {
                      final observacao = _observacoes[index];
                      final corTag = _corTag(context, observacao.tag);
                      final corPersonalizada = _corPersonalizada(
                        context,
                        observacao.cor,
                      );
                      final corDestaque = corPersonalizada ?? corTag;
                      final meuVoto = _usuario.isEmpty
                          ? 0
                          : (observacao.votosUsuarios[_usuario] ?? 0);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        clipBehavior: Clip.antiAlias,
                        color: corPersonalizada?.withValues(alpha: 0.08),
                        child: InkWell(
                          onTap: () => _abrirDetalhe(observacao),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 4, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          Flexible(
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: corTag.withValues(
                                                  alpha: 0.12,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    _iconeTag(observacao.tag),
                                                    size: 15,
                                                    color: corTag,
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Flexible(
                                                    child: Text(
                                                      observacao.tag,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            color: corTag,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          if (observacao.fixado) ...[
                                            const SizedBox(width: 8),
                                            Icon(
                                              Icons.push_pin,
                                              size: 16,
                                              color: cores.primary,
                                            ),
                                          ],
                                          if (observacao.concluido) ...[
                                            const SizedBox(width: 6),
                                            Icon(
                                              Icons.check_circle,
                                              size: 16,
                                              color: Colors.green.shade600,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      iconSize: 20,
                                      onSelected: (acao) {
                                        if (acao == 'abrir') {
                                          _abrirDetalhe(observacao);
                                        }
                                        if (acao == 'editar') {
                                          _abrirFormulario(
                                            observacao: observacao,
                                          );
                                        }
                                        if (acao == 'fixar') {
                                          _alternarFixado(observacao);
                                        }
                                        if (acao == 'concluir') {
                                          _alternarConcluido(observacao);
                                        }
                                        if (acao == 'apagar') {
                                          _excluir(observacao);
                                        }
                                      },
                                      itemBuilder: (context) => [
                                        const PopupMenuItem(
                                          value: 'abrir',
                                          child: ListTile(
                                            leading: Icon(Icons.open_in_new),
                                            title: Text('Abrir'),
                                          ),
                                        ),
                                        const PopupMenuItem(
                                          value: 'editar',
                                          child: ListTile(
                                            leading: Icon(Icons.edit_outlined),
                                            title: Text('Editar'),
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'fixar',
                                          child: ListTile(
                                            leading: Icon(
                                              observacao.fixado
                                                  ? Icons.push_pin_outlined
                                                  : Icons.push_pin,
                                            ),
                                            title: Text(
                                              observacao.fixado
                                                  ? 'Desfixar'
                                                  : 'Fixar no topo',
                                            ),
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'concluir',
                                          child: ListTile(
                                            leading: Icon(
                                              observacao.concluido
                                                  ? Icons.radio_button_unchecked
                                                  : Icons.check_circle_outline,
                                            ),
                                            title: Text(
                                              observacao.concluido
                                                  ? 'Marcar como pendente'
                                                  : 'Marcar como concluído',
                                            ),
                                          ),
                                        ),
                                        const PopupMenuItem(
                                          value: 'apagar',
                                          child: ListTile(
                                            leading: Icon(Icons.delete_outline),
                                            title: Text('Apagar'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 10,
                                    right: 8,
                                  ),
                                  child: Text(
                                    observacao.texto,
                                    maxLines: 7,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodyLarge
                                        ?.copyWith(
                                          height: 1.35,
                                          fontSize: 16,
                                          decoration: observacao.concluido
                                              ? TextDecoration.lineThrough
                                              : null,
                                          color: observacao.concluido
                                              ? cores.onSurfaceVariant
                                              : null,
                                        ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 4,
                                  runSpacing: 2,
                                  children: [
                                    if (corPersonalizada != null)
                                      Container(
                                        width: 10,
                                        height: 10,
                                        margin: const EdgeInsets.only(right: 2),
                                        decoration: BoxDecoration(
                                          color: corDestaque,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    Icon(
                                      Icons.person_outline,
                                      size: 15,
                                      color: cores.onSurfaceVariant,
                                    ),
                                    Text(
                                      observacao.nomeUsuario.isEmpty
                                          ? 'Sem nome'
                                          : observacao.nomeUsuario,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: cores.onSurfaceVariant,
                                          ),
                                    ),
                                    if (observacao.comentarios.isNotEmpty) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.chat_bubble_outline,
                                        size: 13,
                                        color: cores.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        '${observacao.comentarios.length}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: cores.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                    _BotaoVoto(
                                      icone: Icons.thumb_up_alt_outlined,
                                      iconeSelecionado: Icons.thumb_up_alt,
                                      dica: 'Curtir',
                                      total: observacao.votosPositivos,
                                      selecionado: meuVoto == 1,
                                      onTap: () =>
                                          _votar(observacao, positivo: true),
                                    ),
                                    _BotaoVoto(
                                      icone: Icons.thumb_down_alt_outlined,
                                      iconeSelecionado: Icons.thumb_down_alt,
                                      dica: 'Não curtir',
                                      total: observacao.votosNegativos,
                                      selecionado: meuVoto == -1,
                                      onTap: () =>
                                          _votar(observacao, positivo: false),
                                    ),
                                    Text(
                                      _formatarData(observacao.criadoEm),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: cores.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _DadosObservacao {
  final String texto;
  final String tag;
  final bool fixado;
  final bool concluido;
  final String? cor;

  const _DadosObservacao({
    required this.texto,
    required this.tag,
    required this.fixado,
    required this.concluido,
    required this.cor,
  });
}

class _FormularioObservacao extends StatefulWidget {
  final Observacao? observacao;
  final List<String> tagsRecentes;

  const _FormularioObservacao({this.observacao, this.tagsRecentes = const []});

  @override
  State<_FormularioObservacao> createState() => _FormularioObservacaoState();
}

class _FormularioObservacaoState extends State<_FormularioObservacao> {
  /// Rascunho da nova observação. Guarda o texto digitado quando o usuário
  /// fecha o formulário sem salvar, para que ele reapareça ao voltar.
  static String _rascunhoTexto = '';

  late final TextEditingController _textoController;
  late String _tag;
  late bool _fixado;
  late bool _concluido;
  String? _cor;
  String? _erro;
  bool _salvo = false;

  @override
  void initState() {
    super.initState();
    _textoController = TextEditingController(
      text: widget.observacao?.texto ?? _rascunhoTexto,
    );
    _tag = widget.observacao?.tag ?? 'Geral';
    _fixado = widget.observacao?.fixado ?? false;
    _concluido = widget.observacao?.concluido ?? false;
    _cor = widget.observacao?.cor;
  }

  @override
  void dispose() {
    // Em uma nova observação, o texto digitado volta ao rascunho para não
    // se perder quando o usuário fecha o formulário sem salvar.
    if (widget.observacao == null) {
      _rascunhoTexto = _salvo ? '' : _textoController.text;
    }
    _textoController.dispose();
    super.dispose();
  }

  void _salvar() {
    final texto = _textoController.text.trim();
    if (texto.isEmpty) {
      setState(() => _erro = 'Escreva o recado antes de salvar.');
      return;
    }
    _salvo = true;
    Navigator.pop(
      context,
      _DadosObservacao(
        texto: texto,
        tag: _tag,
        fixado: _fixado,
        concluido: _concluido,
        cor: _cor,
      ),
    );
  }

  Color? _corPreview(String? chave) {
    switch (chave) {
      case 'vermelho':
        return Colors.red;
      case 'azul':
        return Colors.blue;
      case 'verde':
        return Colors.green;
      case 'amarelo':
        return Colors.amber;
      case 'roxo':
        return Colors.purple;
      case 'laranja':
        return Colors.orange;
      case 'teal':
        return Colors.teal;
      default:
        return null;
    }
  }

  String _nomeCor(String chave) {
    switch (chave) {
      case 'vermelho':
        return 'Vermelho';
      case 'azul':
        return 'Azul';
      case 'verde':
        return 'Verde';
      case 'amarelo':
        return 'Amarelo';
      case 'roxo':
        return 'Roxo';
      case 'laranja':
        return 'Laranja';
      case 'teal':
        return 'Teal';
      default:
        return 'Padrão';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final editando = widget.observacao != null;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                editando ? 'Editar observação' : 'Nova observação',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Escreva a anotação e personalize como ela aparece.',
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _textoController,
                autofocus: true,
                maxLines: 5,
                maxLength: 2000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Observação',
                  hintText:
                      'Ex: Conferir temperatura da injetora 3 antes do turno.',
                  errorText: _erro,
                  alignLabelWithHint: true,
                ),
                onChanged: (_) {
                  if (_erro != null) setState(() => _erro = null);
                },
              ),
              const SizedBox(height: 4),
              Text(
                'Tag',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              // Filtro de tags - dropdown ao invés de chips horizontais
              SeletorTagObservacao(
                valor: _tag,
                tagsRecentes: widget.tagsRecentes,
                onChanged: (novo) => setState(() => _tag = novo),
              ),
              const SizedBox(height: 16),
              Text(
                'Personalização',
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.push_pin_outlined),
                title: const Text('Fixar no topo'),
                subtitle: const Text('Mantém a anotação no início da lista'),
                value: _fixado,
                onChanged: (valor) => setState(() => _fixado = valor),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.check_circle_outline),
                title: const Text('Marcar como concluído'),
                subtitle: const Text('Riscado para indicar que já foi tratado'),
                value: _concluido,
                onChanged: (valor) => setState(() => _concluido = valor),
              ),
              const SizedBox(height: 8),
              Text(
                'Cor do recado',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final chave in Observacao.coresDisponiveis)
                    _OpcaoCor(
                      nome: _nomeCor(chave),
                      cor: _corPreview(chave),
                      selecionada:
                          (chave == 'padrao' && _cor == null) || _cor == chave,
                      onTap: () => setState(
                        () => _cor = chave == 'padrao' ? null : chave,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _salvar,
                icon: const Icon(Icons.check),
                label: Text(
                  editando ? 'Salvar alterações' : 'Publicar anotação',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpcaoCor extends StatelessWidget {
  final String nome;
  final Color? cor;
  final bool selecionada;
  final VoidCallback onTap;

  const _OpcaoCor({
    required this.nome,
    required this.cor,
    required this.selecionada,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final corExibida = cor ?? cores.surfaceContainerHighest;
    return Tooltip(
      message: nome,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: corExibida,
            shape: BoxShape.circle,
            border: Border.all(
              color: selecionada ? cores.primary : cores.outlineVariant,
              width: selecionada ? 2.5 : 1,
            ),
          ),
          child: selecionada
              ? Icon(
                  Icons.check,
                  size: 18,
                  color: cor == null ? cores.onSurface : Colors.white,
                )
              : cor == null
              ? Icon(Icons.format_color_reset, size: 16, color: cores.onSurface)
              : null,
        ),
      ),
    );
  }
}

class _PaginaDetalheObservacao extends StatefulWidget {
  final String observacaoId;

  const _PaginaDetalheObservacao({required this.observacaoId});

  @override
  State<_PaginaDetalheObservacao> createState() =>
      _PaginaDetalheObservacaoState();
}

class _PaginaDetalheObservacaoState extends State<_PaginaDetalheObservacao> {
  Observacao? _observacao;
  bool _carregando = true;
  bool _mudou = false;
  String _usuario = '';
  String _nomeUsuario = '';
  bool _souAdmin = false;
  final TextEditingController _comentarioController = TextEditingController();
  final FocusNode _comentarioFocus = FocusNode();
  bool _enviandoComentario = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _comentarioController.dispose();
    _comentarioFocus.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    if (_usuario.isEmpty) {
      _usuario = await IdentidadeUsuario.obter();
      _nomeUsuario = await DbService.instance.getNomeUsuario() ?? '';
      _souAdmin =
          await PapeisService.papelGuardado(_usuario) == PapeisService.admin;
    }
    final lista = await DbService.instance.getObservacoes();
    if (!mounted) return;
    Observacao? encontrada;
    for (final o in lista) {
      if (o.id == widget.observacaoId) {
        encontrada = o;
        break;
      }
    }
    // Se não encontrou com filtro vazio (não deveria acontecer), tenta sem filtro.
    encontrada ??= (await DbService.instance.getObservacoes())
        .where((o) => o.id == widget.observacaoId)
        .cast<Observacao?>()
        .firstWhere((_) => true, orElse: () => null);
    if (!mounted) return;
    setState(() {
      _observacao = encontrada;
      _carregando = false;
    });
  }

  Future<void> _salvarObservacao(Observacao atualizada) async {
    await DbService.instance.atualizarObservacao(atualizada);
    _mudou = true;
    await _carregar();
    unawaited(_sincronizarEmBackground());
  }

  /// Registra ou alterna o voto do usuário atual na anotação aberta.
  Future<void> _votar({required bool positivo}) async {
    final obs = _observacao;
    if (obs?.id == null) return;
    try {
      final usuario = _usuario.isEmpty
          ? await IdentidadeUsuario.obter()
          : _usuario;
      await DbService.instance.votarObservacao(
        id: obs!.id!,
        usuario: usuario,
        positivo: positivo,
        legacyUsuario: _nomeUsuario,
      );
      unawaited(Haptico.selecao());
      await _carregar();
      unawaited(_sincronizarEmBackground());
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível registrar o voto: $erro')),
      );
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;
      await SyncService.instance.sincronizar(nomeUsuario: nome);
    } catch (_) {}
  }

  Color _corTag(BuildContext context, String tag) {
    switch (tag) {
      case 'Urgente':
        return Colors.red;
      case 'Produção':
        return Colors.blue;
      case 'Qualidade':
        return Colors.green;
      case 'Manutenção':
        return Colors.orange;
      case 'Segurança':
        return Colors.purple;
      case 'Ideia':
        return Colors.teal;
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  IconData _iconeTag(String tag) {
    switch (tag) {
      case 'Urgente':
        return Icons.priority_high_rounded;
      case 'Produção':
        return Icons.precision_manufacturing_outlined;
      case 'Qualidade':
        return Icons.verified_outlined;
      case 'Manutenção':
        return Icons.build_outlined;
      case 'Segurança':
        return Icons.health_and_safety_outlined;
      case 'Ideia':
        return Icons.lightbulb_outline;
      default:
        return Icons.sticky_note_2_outlined;
    }
  }

  Color? _corPersonalizada(BuildContext context, String? cor) {
    switch (cor) {
      case 'vermelho':
        return Colors.red;
      case 'azul':
        return Colors.blue;
      case 'verde':
        return Colors.green;
      case 'amarelo':
        return Colors.amber;
      case 'roxo':
        return Colors.purple;
      case 'laranja':
        return Colors.orange;
      case 'teal':
        return Colors.teal;
      default:
        return null;
    }
  }

  String _formatarData(DateTime data) {
    return DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(data);
  }

  Future<void> _editar() async {
    final obs = _observacao;
    if (obs == null) return;
    final dados = await showModalBottomSheet<_DadosObservacao>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FormularioObservacao(observacao: obs),
    );
    if (dados == null || !mounted) return;
    final nome = await DbService.instance.getNomeUsuario() ?? '';
    await _salvarObservacao(
      obs.copyWith(
        texto: dados.texto,
        tag: dados.tag,
        nomeUsuario: nome.isEmpty ? obs.nomeUsuario : nome,
        fixado: dados.fixado,
        concluido: dados.concluido,
        cor: dados.cor,
        limparCor: dados.cor == null,
      ),
    );
  }

  Future<void> _alternarFixado() async {
    final obs = _observacao;
    if (obs == null) return;
    await _salvarObservacao(obs.copyWith(fixado: !obs.fixado));
  }

  Future<void> _alternarConcluido() async {
    final obs = _observacao;
    if (obs == null) return;
    await _salvarObservacao(obs.copyWith(concluido: !obs.concluido));
  }

  Future<void> _escolherCor() async {
    final obs = _observacao;
    if (obs == null) return;
    final cor = await showDialog<String>(
      context: context,
      builder: (context) => _DialogoCor(corAtual: obs.cor),
    );
    if (cor == null || !mounted) return;
    final limpar = cor == 'padrao';
    await _salvarObservacao(
      obs.copyWith(cor: limpar ? null : cor, limparCor: limpar),
    );
  }

  Future<void> _duplicar() async {
    final obs = _observacao;
    if (obs == null) return;
    final nome = await DbService.instance.getNomeUsuario() ?? '';
    await DbService.instance.inserirObservacao(
      Observacao(
        texto: obs.texto,
        tag: obs.tag,
        nomeUsuario: nome.isEmpty ? obs.nomeUsuario : nome,
        fixado: obs.fixado,
        concluido: false,
        cor: obs.cor,
        comentarios: const [],
      ),
    );
    _mudou = true;
    // A lista do mural fica atrás desta tela: avisa para recarregar agora,
    // senão a cópia só apareceria quando o usuário voltasse manualmente.
    SyncService.revisaoDados.value++;
    unawaited(_sincronizarEmBackground());
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Recado duplicado.')));
  }

  Future<void> _apagar() async {
    final obs = _observacao;
    if (obs == null) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar observação'),
        content: const Text('Deseja apagar esta anotação?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    await DbService.instance.excluirObservacao(obs.id!);
    unawaited(_sincronizarEmBackground());
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Future<void> _adicionarComentario() async {
    final obs = _observacao;
    final texto = _comentarioController.text.trim();
    if (obs == null || texto.isEmpty || _enviandoComentario) return;
    if (texto.length > 1000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('O comentário deve ter até 1.000 caracteres.'),
        ),
      );
      return;
    }
    setState(() => _enviandoComentario = true);
    try {
      final nome = await DbService.instance.getNomeUsuario() ?? '';
      final usuarioId = _usuario.isEmpty
          ? await IdentidadeUsuario.obter()
          : _usuario;
      final comentario = ComentarioObservacao(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        texto: texto,
        nomeUsuario: nome,
        usuarioId: usuarioId,
        criadoEm: DateTime.now(),
      );
      final atualizados = [...obs.comentarios, comentario];
      await _salvarObservacao(obs.copyWith(comentarios: atualizados));
      _comentarioController.clear();
      _comentarioFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _enviandoComentario = false);
    }
  }

  Future<void> _excluirComentario(ComentarioObservacao comentario) async {
    final obs = _observacao;
    if (obs == null) return;
    final atualizados = obs.comentarios
        .where((c) => c.id != comentario.id)
        .toList();
    await _salvarObservacao(obs.copyWith(comentarios: atualizados));
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final obs = _observacao;
    final meuVoto = obs == null || _usuario.isEmpty
        ? 0
        : (obs.votosUsuarios[_usuario] ?? 0);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.pop(context, _mudou);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Recado'),
          leading: IconButton(
            tooltip: 'Voltar',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context, _mudou),
          ),
          actions: [
            if (obs != null)
              IconButton(
                tooltip: obs.fixado ? 'Desfixar' : 'Fixar no topo',
                icon: Icon(
                  obs.fixado ? Icons.push_pin : Icons.push_pin_outlined,
                ),
                onPressed: _alternarFixado,
              ),
            if (obs != null)
              IconButton(
                tooltip: 'Editar',
                icon: const Icon(Icons.edit_outlined),
                onPressed: _editar,
              ),
            if (obs != null)
              PopupMenuButton<String>(
                onSelected: (acao) {
                  switch (acao) {
                    case 'concluir':
                      _alternarConcluido();
                      break;
                    case 'cor':
                      _escolherCor();
                      break;
                    case 'duplicar':
                      _duplicar();
                      break;
                    case 'apagar':
                      _apagar();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'concluir',
                    child: ListTile(
                      leading: Icon(
                        obs.concluido
                            ? Icons.radio_button_unchecked
                            : Icons.check_circle_outline,
                      ),
                      title: Text(
                        obs.concluido
                            ? 'Marcar como pendente'
                            : 'Marcar como concluído',
                      ),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'cor',
                    child: ListTile(
                      leading: Icon(Icons.palette_outlined),
                      title: Text('Mudar cor'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'duplicar',
                    child: ListTile(
                      leading: Icon(Icons.copy_outlined),
                      title: Text('Duplicar'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'apagar',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline),
                      title: Text('Apagar'),
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : obs == null
            ? const Center(child: Text('Recado não encontrado.'))
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      children: [
                        _buildCabecalho(context, obs, cores),
                        const SizedBox(height: 20),
                        SelectableText(
                          obs.texto,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                height: 1.5,
                                decoration: obs.concluido
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: obs.concluido
                                    ? cores.onSurfaceVariant
                                    : null,
                              ),
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            _MetaInfo(
                              icone: Icons.person_outline,
                              texto: obs.nomeUsuario.isEmpty
                                  ? 'Sem nome'
                                  : obs.nomeUsuario,
                            ),
                            _MetaInfo(
                              icone: Icons.schedule,
                              texto: _formatarData(obs.criadoEm),
                            ),
                            if (obs.comentarios.isNotEmpty)
                              _MetaInfo(
                                icone: Icons.chat_bubble_outline,
                                texto:
                                    '${obs.comentarios.length} comentário(s)',
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Text(
                              'Votação',
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: cores.onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(width: 10),
                            _BotaoVoto(
                              icone: Icons.thumb_up_alt_outlined,
                              iconeSelecionado: Icons.thumb_up_alt,
                              dica: 'Curtir',
                              total: obs.votosPositivos,
                              selecionado: meuVoto == 1,
                              onTap: () => _votar(positivo: true),
                            ),
                            const SizedBox(width: 6),
                            _BotaoVoto(
                              icone: Icons.thumb_down_alt_outlined,
                              iconeSelecionado: Icons.thumb_down_alt,
                              dica: 'Não curtir',
                              total: obs.votosNegativos,
                              selecionado: meuVoto == -1,
                              onTap: () => _votar(positivo: false),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        const Divider(),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.forum_outlined,
                              size: 20,
                              color: cores.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Comentários',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (obs.comentarios.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'Nenhum comentário ainda. Seja o primeiro a comentar.',
                              style: TextStyle(color: cores.onSurfaceVariant),
                            ),
                          )
                        else
                          for (final c in obs.comentarios)
                            _CardComentario(
                              comentario: c,
                              formatarData: _formatarData,
                              podeExcluir:
                                  _souAdmin ||
                                  (c.usuarioId.isNotEmpty &&
                                      c.usuarioId == _usuario),
                              onExcluir: () => _excluirComentario(c),
                            ),
                      ],
                    ),
                  ),
                  _buildComposer(context, cores),
                ],
              ),
      ),
    );
  }

  Widget _buildCabecalho(
    BuildContext context,
    Observacao obs,
    ColorScheme cores,
  ) {
    final corTag = _corTag(context, obs.tag);
    final corPersonalizada = _corPersonalizada(context, obs.cor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (corPersonalizada != null)
          Container(
            height: 6,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: corPersonalizada,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: corTag.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_iconeTag(obs.tag), size: 15, color: corTag),
                  const SizedBox(width: 5),
                  Text(
                    obs.tag,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: corTag,

                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (obs.fixado)
              const Chip(
                avatar: Icon(Icons.push_pin, size: 16),
                label: Text('Fixado'),
                visualDensity: VisualDensity.compact,
              ),
            if (obs.concluido)
              Chip(
                avatar: Icon(
                  Icons.check_circle,
                  size: 16,
                  color: Colors.green.shade600,
                ),
                label: const Text('Concluído'),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildComposer(BuildContext context, ColorScheme cores) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _comentarioController,
                focusNode: _comentarioFocus,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Adicionar comentário...',
                  isDense: true,
                ),
                onSubmitted: (_) => _adicionarComentario(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _enviandoComentario ? null : _adicionarComentario,
              icon: _enviandoComentario
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              tooltip: 'Enviar comentário',
            ),
          ],
        ),
      ),
    );
  }
}

class _CardComentario extends StatelessWidget {
  final ComentarioObservacao comentario;
  final String Function(DateTime) formatarData;
  final bool podeExcluir;
  final VoidCallback onExcluir;

  const _CardComentario({
    required this.comentario,
    required this.formatarData,
    required this.podeExcluir,
    required this.onExcluir,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 16,
              child: Text(
                comentario.nomeUsuario.isNotEmpty
                    ? comentario.nomeUsuario[0].toUpperCase()
                    : '?',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          comentario.nomeUsuario.isEmpty
                              ? 'Sem nome'
                              : comentario.nomeUsuario,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        formatarData(comentario.criadoEm),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: cores.onSurfaceVariant,
                        ),
                      ),
                      if (podeExcluir)
                        IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Remover comentário',
                          onPressed: onExcluir,
                        ),
                    ],
                  ),
                  Text(comentario.texto),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaInfo extends StatelessWidget {
  final IconData icone;
  final String texto;

  const _MetaInfo({required this.icone, required this.texto});

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 15, color: cor),
        const SizedBox(width: 4),
        Text(
          texto,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cor),
        ),
      ],
    );
  }
}

/// Botão compacto de voto (👍 / 👎) com o total ao lado.
class _BotaoVoto extends StatelessWidget {
  final IconData icone;
  final IconData? iconeSelecionado;
  final String dica;
  final int total;
  final bool selecionado;
  final VoidCallback onTap;

  const _BotaoVoto({
    required this.icone,
    this.iconeSelecionado,
    required this.dica,
    required this.total,
    this.selecionado = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final cor = selecionado ? cores.primary : cores.onSurfaceVariant;
    final rotulo = total == 1 ? '1 voto' : '$total votos';
    return Semantics(
      button: true,
      selected: selecionado,
      label: '$dica, $rotulo',
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: selecionado ? 'Remover: $dica' : dica,
        child: ConstrainedBox(
          // Pílula compacta: fica na mesma linha do autor e da data, sem
          // esticar para a largura toda do cartão.
          constraints: const BoxConstraints(minWidth: 44, minHeight: 38),
          child: InkWell(
            borderRadius: BorderRadius.circular(19),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: selecionado
                    ? cores.primary.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(19),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    selecionado ? (iconeSelecionado ?? icone) : icone,
                    size: 16,
                    color: cor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$total',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: selecionado
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: cor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogoCor extends StatelessWidget {
  final String? corAtual;

  const _DialogoCor({required this.corAtual});

  Color? _corPreview(String? chave) {
    switch (chave) {
      case 'vermelho':
        return Colors.red;
      case 'azul':
        return Colors.blue;
      case 'verde':
        return Colors.green;
      case 'amarelo':
        return Colors.amber;
      case 'roxo':
        return Colors.purple;
      case 'laranja':
        return Colors.orange;
      case 'teal':
        return Colors.teal;
      default:
        return null;
    }
  }

  String _nomeCor(String chave) {
    switch (chave) {
      case 'vermelho':
        return 'Vermelho';
      case 'azul':
        return 'Azul';
      case 'verde':
        return 'Verde';
      case 'amarelo':
        return 'Amarelo';
      case 'roxo':
        return 'Roxo';
      case 'laranja':
        return 'Laranja';
      case 'teal':
        return 'Teal';
      default:
        return 'Padrão';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cor do recado'),
      content: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final chave in Observacao.coresDisponiveis)
            _OpcaoCor(
              nome: _nomeCor(chave),
              cor: _corPreview(chave),
              selecionada:
                  (chave == 'padrao' && corAtual == null) || corAtual == chave,
              onTap: () => Navigator.pop(context, chave),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}
