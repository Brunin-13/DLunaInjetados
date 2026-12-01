import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../models/historico.dart';
import 'package:intl/intl.dart';

class HistoricoScreen extends StatefulWidget {
  const HistoricoScreen({super.key});

  @override
  State<HistoricoScreen> createState() => _HistoricoScreenState();
}

class _HistoricoScreenState extends State<HistoricoScreen> {
  List<RegistroHistorico> _registros = [];
  bool _carregando = true;
  String _filtroTipo = 'todos'; // todos, injetora, modelo, calcado, parametro
  String _filtroContexto = ''; // filtro livre por contexto

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    String? tipo;
    if (_filtroTipo != 'todos') tipo = _filtroTipo;
    final registros = await DbService.instance.getHistorico(tipo: tipo);
    // Filtro adicional por contexto (lado cliente, simples)
    final filtrado = _filtroContexto.isEmpty
        ? registros
        : registros.where((r) {
            final ctx = r.contexto ?? '';
            return ctx.toLowerCase().contains(_filtroContexto.toLowerCase());
          }).toList();
    if (mounted)
      setState(() {
        _registros = filtrado;
        _carregando = false;
      });
  }

  String _formatarData(DateTime data) {
    return DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(data);
  }

  IconData _iconeTipo(String tipo) {
    switch (tipo) {
      case 'injetora':
        return Icons.factory;
      case 'modelo':
        return Icons.checkroom;
      case 'calcado':
        return Icons.numbers;
      case 'parametro':
        return Icons.tune;
      default:
        return Icons.history;
    }
  }

  Color _corTipo(String tipo) {
    switch (tipo) {
      case 'injetora':
        return const Color(0xFF1F6FEB);
      case 'modelo':
        return const Color(0xFF2E7D32);
      case 'calcado':
        return const Color(0xFF9C27B0);
      case 'parametro':
        return const Color(0xFFF57C00);
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                value: _filtroTipo,
                items: const [
                  DropdownMenuItem(
                      value: 'todos', child: Text('Todos os registros')),
                  DropdownMenuItem(value: 'injetora', child: Text('Injetoras')),
                  DropdownMenuItem(value: 'modelo', child: Text('Modelos')),
                  DropdownMenuItem(value: 'calcado', child: Text('Calçados')),
                  DropdownMenuItem(
                      value: 'parametro', child: Text('Parâmetros')),
                ],
                onChanged: (valor) {
                  setState(() => _filtroTipo = valor!);
                  _carregar();
                },
                decoration: InputDecoration(
                  labelText: 'Filtrar por tipo',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  filled: true,
                  fillColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (valor) {
                  setState(() => _filtroContexto = valor);
                  _carregar();
                },
                decoration: InputDecoration(
                  hintText:
                      'Buscar por contexto (ex: "Injetora 03 · Modelo X · Calçado 38")',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16)),
                  filled: true,
                  fillColor:
                      Theme.of(context).colorScheme.surfaceContainerHighest,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _registros.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.history, size: 64, color: Colors.grey),
                          SizedBox(height: 16),
                          Text('Nenhum registro de alteração'),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _registros.length,
                      itemBuilder: (context, index) {
                        final reg = _registros[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor:
                                  _corTipo(reg.tipo).withOpacity(0.1),
                              child: Icon(_iconeTipo(reg.tipo),
                                  color: _corTipo(reg.tipo)),
                            ),
                            title: Text(
                              reg.nomeUsuario,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text('${reg.tabela} - ${reg.campo}',
                                    style: const TextStyle(color: Colors.grey)),
                                if (reg.contexto != null &&
                                    reg.contexto!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      reg.contexto!,
                                      style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                if (reg.valorAntigo != null ||
                                    reg.valorNovo != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'De: ${reg.valorAntigo ?? '-'} → Para: ${reg.valorNovo ?? '-'}',
                                    ),
                                  ),
                                const SizedBox(height: 4),
                                Text(
                                  _formatarData(reg.dataHora),
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey),
                                ),
                              ],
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
