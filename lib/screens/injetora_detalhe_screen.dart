import 'package:material_ui/material_ui.dart';
import '../models/injetora.dart';
import '../config/unidades.dart';
import 'aquecimento_modelos_screen.dart';
import 'copiar_maquina_sheet.dart';
import 'modelos_da_injetora_screen.dart';
import 'parametros_categoria_screen.dart';

class InjetoraDetalheScreen extends StatefulWidget {
  final Injetora injetora;

  const InjetoraDetalheScreen({super.key, required this.injetora});

  @override
  State<InjetoraDetalheScreen> createState() => _InjetoraDetalheScreenState();
}

class _InjetoraDetalheScreenState extends State<InjetoraDetalheScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _versaoParametros = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _atualizarModelosDaInjetora() {
    if (mounted) {
      setState(() => _versaoParametros++);
    }
  }

  Future<void> _abrirCopiaEntreMaquinas() async {
    await mostrarCopiarEntreMaquinas(
      context: context,
      injetora: widget.injetora,
    );
    if (!mounted) return;
    setState(() => _versaoParametros++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.injetora.nome),
        actions: [
          IconButton(
            tooltip: 'Copiar configurações para outra máquina',
            icon: const Icon(Icons.copy_all_rounded),
            onPressed: _abrirCopiaEntreMaquinas,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Modelos', icon: Icon(Icons.checkroom)),
            Tab(text: 'Dosagens', icon: Icon(Icons.fitness_center)),
            Tab(text: 'Fluxo', icon: Icon(Icons.water_drop)),
            Tab(text: 'Pressão', icon: Icon(Icons.speed)),
            Tab(text: 'Aquecimento', icon: Icon(Icons.thermostat)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          ModelosDaInjetoraScreen(
            key: ValueKey('modelos-$_versaoParametros'),
            injetora: widget.injetora,
            onModelosAtualizados: _atualizarModelosDaInjetora,
          ),
          ParametrosCategoriaScreen(
            key: ValueKey('dosagem-$_versaoParametros'),
            injetora: widget.injetora,
            categoria: 'dosagem',
            unidade: Unidades.dosagem,
          ),
          ParametrosCategoriaScreen(
            key: ValueKey('fluxo-$_versaoParametros'),
            injetora: widget.injetora,
            categoria: 'fluxo',
            unidade: Unidades.fluxo,
          ),
          ParametrosCategoriaScreen(
            key: ValueKey('pressao-$_versaoParametros'),
            injetora: widget.injetora,
            categoria: 'pressao',
            unidade: Unidades.pressao,
          ),
          AquecimentoModelosScreen(injetora: widget.injetora),
        ],
      ),
    );
  }
}
