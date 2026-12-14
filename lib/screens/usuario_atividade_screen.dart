import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/presenca.dart';
import '../services/presenca_service.dart';
import '../utils/presenca_visual.dart';
import '../utils/status_presenca.dart';

/// Atividade de um membro: as 20 alterações mais recentes, com opção de
/// carregar mais. Só mostra ação, contexto, data e hora — nunca valores
/// antigos/novos, token, telefone ou e-mail.
class UsuarioAtividadeScreen extends StatefulWidget {
  const UsuarioAtividadeScreen({super.key, required this.membro});

  final MembroPresenca membro;

  @override
  State<UsuarioAtividadeScreen> createState() => _UsuarioAtividadeScreenState();
}

class _UsuarioAtividadeScreenState extends State<UsuarioAtividadeScreen> {
  static const int _porPagina = 20;

  final List<AtividadePresenca> _itens = [];
  bool _carregando = true;
  bool _carregandoMais = false;
  bool _offline = false;
  bool _temMais = false;
  DateTime? _atualizadoEm;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    if (mounted) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }
    try {
      final lista = await PresencaService.instance.atividade(
        widget.membro.userId,
        limite: _porPagina,
      );
      if (!mounted) return;
      setState(() {
        _itens
          ..clear()
          ..addAll(lista.itens);
        _offline = lista.offline;
        _temMais = lista.temMais;
        _atualizadoEm = lista.atualizadoEm;
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erro = '$erro';
        _carregando = false;
      });
    }
  }

  Future<void> _carregarMais() async {
    if (_carregandoMais || !_temMais || _itens.isEmpty) return;
    setState(() => _carregandoMais = true);
    try {
      final lista = await PresencaService.instance.atividade(
        widget.membro.userId,
        limite: _porPagina,
        antesDe: _itens.last.dataHora,
      );
      if (!mounted) return;
      final conhecidos = {
        for (final item in _itens) _chave(item),
      };
      setState(() {
        for (final item in lista.itens) {
          if (conhecidos.add(_chave(item))) _itens.add(item);
        }
        _offline = lista.offline;
        _temMais = lista.temMais && lista.itens.isNotEmpty;
        _carregandoMais = false;
      });
      if (lista.itens.isEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não há mais alterações para mostrar.')),
        );
      }
    } catch (erro) {
      if (!mounted) return;
      setState(() => _carregandoMais = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível carregar mais: $erro')),
      );
    }
  }

  String _chave(AtividadePresenca item) =>
      '${item.tipo}|${item.tabela}|${item.campo}|${item.contexto}|'
      '${item.dataHora.millisecondsSinceEpoch}';

  @override
  Widget build(BuildContext context) {
    final cor = PresencaVisual.cor(widget.membro.status);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.membro.nome),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _carregar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _cabecalho(cor),
            const SizedBox(height: 12),
            if (_offline) ...[
              _avisoOffline(),
              const SizedBox(height: 12),
            ],
            if (_carregando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_erro != null)
              _estadoErro()
            else if (_itens.isEmpty)
              _estadoVazio()
            else ...[
              Text(
                'Alterações recentes',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final item in _itens) _linha(item),
              if (_temMais)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    onPressed: _carregandoMais ? null : _carregarMais,
                    icon: _carregandoMais
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.expand_more_rounded),
                    label: Text(
                      _carregandoMais ? 'Carregando...' : 'Carregar mais',
                    ),
                  ),
                ),
              if (_atualizadoEm != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Atualizado em ${_dataHora(_atualizadoEm!)}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cabecalho(Color cor) {
    final cores = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: cores.primaryContainer,
              child: Text(
                widget.membro.nome.isEmpty
                    ? '?'
                    : widget.membro.nome[0].toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  color: cores.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.membro.nome,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    StatusPresenca.rotulo(widget.membro.status),
                    style: TextStyle(color: cor, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Último sincronismo: ${_ultimoSync(widget.membro.ultimoSync)}',
                    style: TextStyle(color: cores.onSurfaceVariant),
                  ),
                  Text(
                    '${widget.membro.alteracoesHoje} '
                    '${widget.membro.alteracoesHoje == 1 ? 'alteração' : 'alterações'} hoje',
                    style: TextStyle(color: cores.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _linha(AtividadePresenca item) {
    final cores = Theme.of(context).colorScheme;
    final acao = PresencaVisual.acao(item.tipo, item.campo);
    final complemento = PresencaVisual.complemento(item.tipo, item.campo);
    final contexto = (item.contexto ?? '').trim();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: cores.primaryContainer,
          child: Icon(
            PresencaVisual.iconeAtividade(item.tipo),
            size: 20,
            color: cores.onPrimaryContainer,
          ),
        ),
        title: Text(
          complemento.isEmpty ? acao : '$acao $complemento',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (contexto.isNotEmpty)
              Text(
                contexto,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
            Text(
              _dataHora(item.dataHora),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avisoOffline() {
    final cores = Theme.of(context).colorScheme;
    return Card(
      color: cores.surfaceContainerHighest.withValues(alpha: 0.6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.cloud_off_rounded, color: cores.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _atualizadoEm == null
                    ? 'Sem conexão. Mostrando a última atividade salva.'
                    : 'Sem conexão. Mostrando a atividade salva em '
                          '${_dataHora(_atualizadoEm!)}. As alterações feitas '
                          'offline aparecem aqui depois da sincronização.',
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _estadoVazio() {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Icon(Icons.history_toggle_off_rounded, size: 52, color: cores.primary),
          const SizedBox(height: 12),
          Text(
            'Nenhuma alteração registrada',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'As alterações aparecem aqui depois que o aparelho da pessoa '
            'sincronizar com a nuvem.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cores.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _estadoErro() {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 52, color: cores.primary),
          const SizedBox(height: 12),
          Text(
            'Não foi possível carregar a atividade',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Verifique a internet e tente de novo.\n\n$_erro',
            textAlign: TextAlign.center,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: cores.onSurfaceVariant),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _carregar,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar de novo'),
          ),
        ],
      ),
    );
  }

  String _ultimoSync(DateTime? data) {
    if (data == null) return 'ainda não sincronizou';
    return _dataHora(data);
  }

  String _dataHora(DateTime data) {
    return DateFormat('dd/MM/yyyy HH:mm').format(data.toLocal());
  }
}
