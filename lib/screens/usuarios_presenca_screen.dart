import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/presenca.dart';
import '../services/presenca_service.dart';
import '../utils/presenca_visual.dart';
import '../utils/status_presenca.dart';
import 'escolher_status_sheet.dart';
import 'usuario_atividade_screen.dart';

/// Aba pública **Usuários**: quem está na fábrica e o que cada um fez.
///
/// Qualquer membro pode ver a lista. Ninguém altera o status, o sinal ou a
/// atividade de outra conta: o servidor só aceita a alteração da própria
/// linha. Esta tela não mostra código, token, telefone, e-mail nem valores
/// antigos/novos dos campos.
class UsuariosPresencaScreen extends StatefulWidget {
  const UsuariosPresencaScreen({super.key});

  @override
  State<UsuariosPresencaScreen> createState() => _UsuariosPresencaScreenState();
}

class _UsuariosPresencaScreenState extends State<UsuariosPresencaScreen> {
  final TextEditingController _busca = TextEditingController();
  ListaPresenca? _lista;
  bool _carregando = true;
  String? _erro;

  String get _meuId => Supabase.instance.client.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    PresencaService.statusEscolhido.addListener(_aoMudarStatus);
    _carregar();
  }

  @override
  void dispose() {
    PresencaService.statusEscolhido.removeListener(_aoMudarStatus);
    _busca.dispose();
    super.dispose();
  }

  void _aoMudarStatus() {
    if (mounted) setState(() {});
  }

  Future<void> _carregar() async {
    if (mounted) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }
    try {
      final lista = await PresencaService.instance.listar();
      if (!mounted) return;
      setState(() {
        _lista = lista;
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

  Future<void> _escolherStatus() async {
    final atual = PresencaService.statusEscolhido.value;
    final escolhido = await abrirEscolhaDeStatus(context, atual: atual);
    if (escolhido == null || !mounted) return;
    final enviado = await PresencaService.instance.definirStatus(escolhido);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enviado
              ? 'Status atualizado para ${StatusPresenca.rotulo(escolhido)}.'
              : 'Status salvo no aparelho. Será enviado quando houver conexão.',
        ),
      ),
    );
  }

  Future<void> _abrirAtividade(MembroPresenca membro) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => UsuarioAtividadeScreen(membro: membro),
      ),
    );
  }

  List<MembroPresenca> get _visiveis {
    final membros = _lista?.membros ?? const <MembroPresenca>[];
    final termo = _busca.text.trim().toLowerCase();
    if (termo.isEmpty) return List.of(membros);
    return membros
        .where((membro) => membro.nome.toLowerCase().contains(termo))
        .toList();
  }

  bool get _semConexao => _lista?.offline == true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Usuários'),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: _carregando ? null : _carregar,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _corpo(),
    );
  }

  Widget _corpo() {
    if (_carregando && _lista == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_erro != null && _lista == null) {
      return _estadoErro();
    }

    final membros = _visiveis;
    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _meuStatus(),
          const SizedBox(height: 12),
          if (_lista?.mensagem != null) _aviso(_lista!.mensagem!),
          if (_semConexao) ...[
            _avisoOffline(),
            const SizedBox(height: 12),
          ],
          if (membros.isNotEmpty) ...[
            TextField(
              controller: _busca,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar pessoa',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _busca.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpar busca',
                        onPressed: () {
                          _busca.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${membros.length} ${membros.length == 1 ? 'pessoa' : 'pessoas'}',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (membros.isEmpty)
            _estadoVazio()
          else
            for (final membro in membros) ...[
              _cartaoMembro(membro),
              const SizedBox(height: 8),
            ],
          if (_lista?.atualizadoEm != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Lista atualizada em ${_dataHora(_lista!.atualizadoEm!)}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _meuStatus() {
    final status = PresencaService.statusEscolhido.value;
    final cor = PresencaVisual.cor(status);
    return Card(
      color: cor.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cor.withValues(alpha: 0.35)),
      ),
      child: ListTile(
        onTap: _escolherStatus,
        leading: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
        ),
        title: const Text(
          'Meu status',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${StatusPresenca.rotulo(status)} · toque para trocar',
        ),
        trailing: const Icon(Icons.expand_more_rounded),
      ),
    );
  }

  Widget _cartaoMembro(MembroPresenca membro) {
    final cores = Theme.of(context).colorScheme;
    final souEu = membro.userId == _meuId;
    // O valor real do próprio status está no aparelho; para os outros o
    // servidor já devolve "Offline" quando a escolha é Invisível.
    final statusExibido = souEu
        ? PresencaService.statusEscolhido.value
        : membro.status;
    final cor = PresencaVisual.cor(statusExibido);
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: () => _abrirAtividade(membro),
        leading: Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: cores.primaryContainer,
              child: Text(
                membro.nome.isEmpty ? '?' : membro.nome[0].toUpperCase(),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: cores.onPrimaryContainer,
                ),
              ),
            ),
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: 15,
                height: 15,
                decoration: BoxDecoration(
                  color: cor,
                  shape: BoxShape.circle,
                  border: Border.all(color: cores.surface, width: 2),
                ),
              ),
            ),
          ],
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                membro.nome,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (souEu) ...[
              const SizedBox(width: 6),
              Text(
                '(você)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cores.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              StatusPresenca.rotulo(statusExibido),
              style: TextStyle(color: cor, fontWeight: FontWeight.w700),
            ),
            Text(
              'Último sincronismo: ${_ultimoSync(membro.ultimoSync)}',
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
            Text(
              '${membro.alteracoesHoje} '
              '${membro.alteracoesHoje == 1 ? 'alteração' : 'alterações'} hoje',
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
          ],
        ),
        isThreeLine: true,
        trailing: souEu
            ? IconButton(
                tooltip: 'Trocar meu status',
                onPressed: _escolherStatus,
                icon: Icon(PresencaVisual.icone(statusExibido), color: cor),
              )
            : const Icon(Icons.chevron_right_rounded),
      ),
    );
  }

  Widget _aviso(String texto) {
    final cores = Theme.of(context).colorScheme;
    return Card(
      color: cores.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: cores.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                texto,
                style: TextStyle(color: cores.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avisoOffline() {
    final cores = Theme.of(context).colorScheme;
    final em = _lista?.atualizadoEm;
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
                em == null
                    ? 'Sem conexão. Mostrando a última lista salva neste '
                          'aparelho.'
                    : 'Sem conexão. Mostrando a lista salva em '
                          '${_dataHora(em)}.',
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
    final semNada = (_lista?.membros ?? const []).isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Column(
        children: [
          Icon(
            semNada ? Icons.groups_rounded : Icons.search_off_rounded,
            size: 52,
            color: cores.primary,
          ),
          const SizedBox(height: 12),
          Text(
            semNada
                ? _semConexao
                      ? 'Nenhuma lista salva ainda'
                      : 'Nenhum membro na fábrica'
                : 'Ninguém encontrado',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            semNada
                ? 'Conecte-se à internet e puxe a lista para baixo. A equipe '
                      'aparece depois que cada pessoa entra na fábrica com esta '
                      'versão do app.'
                : 'Tente outro nome ou limpe a busca.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cores.onSurfaceVariant),
          ),
          if (semNada) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _carregar,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Tentar de novo'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _estadoErro() {
    final cores = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 52, color: cores.primary),
            const SizedBox(height: 12),
            Text(
              'Não foi possível carregar a equipe',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Verifique a internet e tente de novo. Se a mensagem continuar, '
              'confira a migration da equipe no Supabase.\n\n$_erro',
              textAlign: TextAlign.center,
              maxLines: 5,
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
      ),
    );
  }

  String _ultimoSync(DateTime? data) {
    if (data == null) return 'ainda não sincronizou';
    return _dataHora(data);
  }

  String _dataHora(DateTime data) {
    final local = data.toLocal();
    final hoje = DateTime.now();
    final mesmoDia =
        local.year == hoje.year &&
        local.month == hoje.month &&
        local.day == hoje.day;
    return DateFormat(mesmoDia ? 'HH:mm' : 'dd/MM/yyyy HH:mm').format(local);
  }
}
