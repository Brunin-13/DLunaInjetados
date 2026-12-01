import 'package:flutter/material.dart';
import '../models/injetora.dart';
import '../config/unidades.dart';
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
    _tabController = TabController(length: 4, vsync: this);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.injetora.nome),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Modelos', icon: Icon(Icons.checkroom)),
            Tab(text: 'Dosagens', icon: Icon(Icons.fitness_center)),
            Tab(text: 'Fluxo', icon: Icon(Icons.water_drop)),
            Tab(text: 'Pressão', icon: Icon(Icons.speed)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          ModelosDaInjetoraScreen(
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
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ModelosDaInjetoraScreen(
                    injetora: widget.injetora,
                    onModelosAtualizados: _atualizarModelosDaInjetora,
                  ),
                ),
              ).then((_) => _atualizarModelosDaInjetora()),
              icon: const Icon(Icons.add),
              label: const Text('Vincular modelo'),
            )
          : null,
    );
  }
}
