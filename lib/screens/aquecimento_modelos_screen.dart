import 'package:material_ui/material_ui.dart';
import '../config/unidades.dart';
import '../models/aquecimento_modelo.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../utils/exclusao.dart';
import '../widgets/esqueleto.dart';

class AquecimentoModelosScreen extends StatefulWidget {
  final Injetora injetora;

  const AquecimentoModelosScreen({super.key, required this.injetora});

  @override
  State<AquecimentoModelosScreen> createState() =>
      _AquecimentoModelosScreenState();
}

class _AquecimentoModelosScreenState extends State<AquecimentoModelosScreen> {
  List<_ItemAquecimento> _itens = [];
  bool _carregando = true;
  Object? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final modeloIds = await DbService.instance
          .getModeloIdsVinculadosAInjetora(widget.injetora.id!);
      final modelos = await DbService.instance.getModelos();
      final aquecimentos = await DbService.instance
          .getAquecimentosModeloPorInjetora(widget.injetora.id!);
      final aquecimentosPorModelo = {
        for (final item in aquecimentos) item.modeloId: item,
      };
      final modelosVinculados =
          modelos
              .where(
                (modelo) => modelo.id != null && modeloIds.contains(modelo.id),
              )
              .map(
                (modelo) => _ItemAquecimento(
                  modelo: modelo,
                  aquecimento: aquecimentosPorModelo[modelo.id],
                ),
              )
              .toList()
            ..sort((a, b) => a.modelo.nome.compareTo(b.modelo.nome));

      if (!mounted) return;
      setState(() {
        _itens = modelosVinculados;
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

  Future<void> _editar(_ItemAquecimento item) async {
    final controller = TextEditingController(
      text: item.aquecimento?.aquecimento.toString() ?? '',
    );
    final formKey = GlobalKey<FormState>();
    final resultado = await showDialog<_ResultadoAquecimento>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Aquecimento · ${item.modelo.nome}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Temperatura (${Unidades.aquecimento})',
              suffixText: Unidades.aquecimento,
            ),
            validator: (texto) {
              final valor = double.tryParse(
                (texto ?? '').trim().replaceAll(',', '.'),
              );
              if (valor == null || !valor.isFinite || valor <= 0) {
                return 'Informe uma temperatura maior que zero.';
              }
              return null;
            },
          ),
        ),
        actions: [
          if (item.aquecimento != null)
            TextButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                const _ResultadoAquecimento.limpar(),
              ),
              child: const Text('Limpar valor'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              final valor = double.parse(
                controller.text.trim().replaceAll(',', '.'),
              );
              Navigator.pop(dialogContext, _ResultadoAquecimento.salvar(valor));
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );

    controller.dispose();
    if (resultado == null || !mounted) return;

    try {
      final registroId = AquecimentoModelo.idPara(
        widget.injetora.id!,
        item.modelo.id!,
      );
      if (resultado.limpar) {
        if (!await podeExcluirPorChaveOuAvisar(
          context,
          tabela: 'aquecimentos_modelo',
          where: 'injetora_id = ? AND modelo_id = ?',
          argumentos: [widget.injetora.id!, item.modelo.id!],
        )) {
          return;
        }
        await DbService.instance.excluirAquecimentoModelo(
          widget.injetora.id!,
          item.modelo.id!,
        );
      } else {
        final valor = resultado.valor;
        if (valor == null) {
          throw StateError('Resultado de aquecimento sem valor.');
        }
        await DbService.instance.salvarAquecimentoModelo(
          injetoraId: widget.injetora.id!,
          modeloId: item.modelo.id!,
          aquecimento: valor,
        );
      }
      await DbService.instance.adicionarHistorico(
        tipo: 'parametro',
        tabela: 'aquecimentos_modelo',
        registroId: registroId,
        campo: resultado.limpar ? 'remocao_aquecimento' : 'aquecimento',
        valorAntigo: item.aquecimento?.aquecimento.toString(),
        valorNovo: resultado.limpar
            ? null
            : '${resultado.valor} ${Unidades.aquecimento}',
        contexto: '${widget.injetora.nome} · ${item.modelo.nome}',
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
      await _carregar();
      await _sincronizarEmBackground();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível salvar o aquecimento: $erro')),
      );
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
              'Aquecimento salvo no aparelho; sincronização pendente: '
              '${resultado['mensagem']}',
            ),
          ),
        );
      }
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Aquecimento salvo no aparelho; erro ao sincronizar: $erro',
          ),
        ),
      );
    }
  }

  String _formatar(double valor) => valor == valor.toInt()
      ? valor.toInt().toString()
      : valor.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const EsqueletoLista();
    }
    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Não foi possível carregar o aquecimento: $_erro'),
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
      );
    }
    if (_itens.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Vincule um modelo a esta injetora para configurar o aquecimento.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Aquecimento por modelo',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Cada modelo tem uma temperatura única nesta injetora, '
            'independente da numeração.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          for (final item in _itens)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.tertiaryContainer,
                  child: Icon(
                    Icons.local_fire_department_outlined,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                ),
                title: Text(
                  item.modelo.nome,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  item.aquecimento == null
                      ? 'Aquecimento não definido'
                      : '${_formatar(item.aquecimento!.aquecimento)} '
                            '${Unidades.aquecimento}',
                ),
                trailing: IconButton(
                  tooltip: 'Configurar aquecimento do modelo',
                  onPressed: () => _editar(item),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ItemAquecimento {
  final ModeloSapato modelo;
  final AquecimentoModelo? aquecimento;

  const _ItemAquecimento({required this.modelo, required this.aquecimento});
}

class _ResultadoAquecimento {
  final bool limpar;
  final double? valor;

  const _ResultadoAquecimento._({required this.limpar, this.valor});

  const _ResultadoAquecimento.limpar() : this._(limpar: true);

  const _ResultadoAquecimento.salvar(double valor)
    : this._(limpar: false, valor: valor);
}
