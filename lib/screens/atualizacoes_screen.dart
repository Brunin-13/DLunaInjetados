import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/paleta.dart';
import '../models/app_release.dart';
import '../services/app_update_service.dart';
import '../widgets/update_download_dialog.dart';

/// Central de atualizações: mostra a versão instalada, a versão publicada,
/// as notas e os botões para baixar/instalar ou abrir a página da release.
class AtualizacoesScreen extends StatefulWidget {
  const AtualizacoesScreen({super.key});

  @override
  State<AtualizacoesScreen> createState() => _AtualizacoesScreenState();
}

class _AtualizacoesScreenState extends State<AtualizacoesScreen> {
  PackageInfo? _informacoes;
  AppRelease? _disponivel;
  Object? _erro;
  bool _carregando = true;
  DateTime? _verificadoEm;

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _verificar();
  }

  Future<void> _verificar() async {
    if (mounted) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }
    try {
      final informacoes = await PackageInfo.fromPlatform();
      final disponivel = await AppUpdateService.instance.checkForUpdate();
      if (!mounted) return;
      setState(() {
        _informacoes = informacoes;
        _disponivel = disponivel;
        _verificadoEm = DateTime.now();
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erro = erro;
        _verificadoEm = DateTime.now();
        _carregando = false;
      });
    }
  }

  Future<void> _baixarEInstalar() async {
    final release = _disponivel;
    if (release == null) return;
    final abriu = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDownloadDialog(release: release),
    );
    if (abriu == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Confirme a instalação na tela do Android.'),
        ),
      );
    }
  }

  Future<void> _abrirPaginaDaRelease() async {
    try {
      final abriu = await launchUrl(
        AppUpdateService.instance.releasePageUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!abriu) throw StateError('Nenhum navegador disponível.');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível abrir o navegador. Acesse '
            'github.com/Brunin-13/DLunaInjetados/releases',
          ),
        ),
      );
    }
  }

  String _mensagemErro(Object erro) {
    final texto = erro.toString();
    if (texto.contains('SocketException') ||
        texto.contains('Failed host lookup') ||
        texto.contains('Network is unreachable')) {
      return 'Sem conexão com a internet. Verifique a rede e tente de novo.';
    }
    if (texto.contains('TimeoutException')) {
      return 'A verificação demorou demais. Tente novamente.';
    }
    if (texto.contains('HTTP 404')) {
      return 'Ainda não há uma versão publicada para baixar.';
    }
    if (texto.contains('FormatException')) {
      return 'O arquivo de atualização veio inválido. Tente novamente.';
    }
    return 'Não foi possível verificar agora. Tente novamente em instantes.';
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Atualizações')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _verificar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              if (_carregando) ...[
                const LinearProgressIndicator(minHeight: 3),
                const SizedBox(height: 12),
              ],
              _cartaoVersao(cores),
              if (_erro != null) ...[
                const SizedBox(height: 12),
                _cartaoErro(cores),
              ],
              if (_disponivel != null) ...[
                const SizedBox(height: 12),
                _cartaoDisponivel(),
                if (_disponivel!.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _cartaoNotas(),
                ],
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: _carregando ? null : _verificar,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Verificar novamente'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: _abrirPaginaDaRelease,
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Abrir página da release'),
                ),
              ),
              const SizedBox(height: 20),
              _cartaoComoFunciona(cores),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cartaoVersao(ColorScheme cores) {
    final temAtualizacao = _disponivel != null;
    final temErro = _erro != null;
    final carregando = _carregando;
    final cor = carregando
        ? cores.primary
        : temAtualizacao
        ? Paleta.pendente
        : temErro
        ? cores.error
        : Paleta.sucesso;
    final icone = carregando
        ? Icons.sync_rounded
        : temAtualizacao
        ? Icons.system_update_rounded
        : temErro
        ? Icons.error_outline_rounded
        : Icons.verified_rounded;
    final titulo = carregando
        ? 'Verificando atualizações...'
        : temAtualizacao
        ? 'Atualização disponível'
        : temErro
        ? 'Verificação incompleta'
        : 'Você está atualizado';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icone, color: cor, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    titulo,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _linhaVersao(
              'Instalada',
              _informacoes == null
                  ? '—'
                  : '${_informacoes!.version} (${_informacoes!.buildNumber})',
              cores,
            ),
            const SizedBox(height: 8),
            _linhaVersao(
              'Disponível',
              carregando
                  ? 'Verificando...'
                  : _disponivel == null
                  ? (temErro ? 'Não verificada' : 'A mesma')
                  : '${_disponivel!.version} (${_disponivel!.buildNumber})',
              cores,
              destaque: temAtualizacao ? Paleta.pendente : null,
            ),
            if (_verificadoEm != null) ...[
              const SizedBox(height: 10),
              Text(
                'Última verificação: '
                '${DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(_verificadoEm!)}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
              ),
            ],
            if (temAtualizacao) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: _baixarEInstalar,
                  icon: const Icon(Icons.download_rounded),
                  label: Text('Baixar e instalar ${_disponivel!.version}'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _linhaVersao(
    String rotulo,
    String valor,
    ColorScheme cores, {
    Color? destaque,
  }) {
    return Row(
      children: [
        Flexible(
          flex: 2,
          child: Text(
            rotulo,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: cores.onSurfaceVariant),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 3,
          child: Text(
            valor,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: destaque,
            ),
          ),
        ),
      ],
    );
  }

  Widget _cartaoDisponivel() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.new_releases_rounded),
        title: Text('Versão ${_disponivel!.version} pronta para instalar'),
        subtitle: const Text(
          'O Android vai pedir confirmação. Seus dados locais continuam no '
          'aparelho.',
        ),
      ),
    );
  }

  Widget _cartaoNotas() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'O que mudou',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              _disponivel!.releaseNotes,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoErro(ColorScheme cores) {
    return Card(
      color: cores.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: cores.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _mensagemErro(_erro!),
                style: TextStyle(color: cores.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoComoFunciona(ColorScheme cores) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Como funciona',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              _android
                  ? 'O app consulta a release mais recente do GitHub. Quando há '
                        'um build novo, baixa o APK e abre o instalador do '
                        'Android.\n\nNa primeira instalação, o Android pode pedir '
                        'para permitir "instalar apps desconhecidos". Depois '
                        'disso, as próximas atualizações são só tocar em '
                        'Verificar atualizações.'
                  : 'A instalação automática de APK está disponível no Android. '
                        'Neste aparelho, use o botão da página da release para '
                        'baixar manualmente.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: cores.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
