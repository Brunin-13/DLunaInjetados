import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';

import '../models/app_release.dart';
import '../services/app_update_service.dart';

class UpdateDownloadDialog extends StatefulWidget {
  final AppRelease release;

  const UpdateDownloadDialog({super.key, required this.release});

  @override
  State<UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends State<UpdateDownloadDialog> {
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _download());
  }

  Future<void> _download() async {
    setState(() {
      _error = null;
      _receivedBytes = 0;
      _totalBytes = 0;
    });
    try {
      final result = await AppUpdateService.instance.downloadAndOpenInstaller(
        widget.release,
        onProgress: (receivedBytes, totalBytes) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = receivedBytes;
            _totalBytes = totalBytes;
          });
        },
      );
      if (result.type != ResultType.done) {
        throw AppUpdateException(
          'Não foi possível abrir o instalador: ${result.message}',
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (erro) {
      if (mounted) {
        setState(() => _error = mensagemDeErroDeAtualizacao(erro));
      }
    }
  }

  String _formatarBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final progresso = _totalBytes > 0
        ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0)
        : null;

    return AlertDialog(
      title: Text(
        _error == null ? 'Baixando atualização' : 'Falha ao atualizar',
      ),
      content: _error == null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(value: progresso),
                const SizedBox(height: 12),
                Text(
                  _totalBytes > 0
                      ? '${_formatarBytes(_receivedBytes)} de '
                            '${_formatarBytes(_totalBytes)}'
                      : '${_formatarBytes(_receivedBytes)} baixados',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Depois do download, confirme a instalação na tela do Android.',
                  textAlign: TextAlign.center,
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded, size: 40),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
              ],
            ),
      actions: [
        if (_error != null) ...[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Fechar'),
          ),
          FilledButton(
            onPressed: _download,
            child: const Text('Tentar novamente'),
          ),
        ],
      ],
    );
  }
}
