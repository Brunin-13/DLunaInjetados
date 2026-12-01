import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../models/modelo_sapato.dart';

class SelecaoModeloScreen extends StatefulWidget {
  final String injetoraId;
  final List<String> modelosJaVinculados;

  const SelecaoModeloScreen({
    super.key,
    required this.injetoraId,
    required this.modelosJaVinculados,
  });

  @override
  State<SelecaoModeloScreen> createState() => _SelecaoModeloScreenState();
}

class _SelecaoModeloScreenState extends State<SelecaoModeloScreen> {
  List<ModeloSapato> _modelos = [];
  bool _carregando = true;
  String _busca = '';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final db = await DbService.instance.database;
    final maps = await db.query(
      'modelos_sapato',
      where:
          'deletado_em IS NULL AND id NOT IN (${widget.modelosJaVinculados.map((_) => '?').join(',')}) AND (nome LIKE ? OR codigo LIKE ?)',
      whereArgs: [
        ...widget.modelosJaVinculados,
        '%$_busca%',
        '%$_busca%',
      ],
      orderBy: 'nome ASC',
    );
    if (mounted)
      setState(() {
        _modelos = maps.map((m) => ModeloSapato.fromMap(m)).toList();
        _carregando = false;
      });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Selecionar modelo'),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(kToolbarHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (valor) {
                setState(() => _busca = valor);
                _carregar();
              },
              decoration: InputDecoration(
                hintText: 'Buscar por nome ou código',
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
        ),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _modelos.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.checkroom, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('Nenhum modelo disponível'),
                      Text('Todos os modelos já estão vinculados',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _modelos.length,
                  itemBuilder: (context, index) {
                    final mod = _modelos[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        title: Text(
                          mod.nome,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (mod.codigo != null && mod.codigo!.isNotEmpty)
                              Text('Código: ${mod.codigo}'),
                            if (mod.cor != null && mod.cor!.isNotEmpty)
                              Text('Cor: ${mod.cor}'),
                          ],
                        ),
                        trailing: const Icon(Icons.add_circle,
                            color: Color(0xFF1F6FEB)),
                        onTap: () => Navigator.pop(context, mod.id),
                      ),
                    );
                  },
                ),
    );
  }
}
