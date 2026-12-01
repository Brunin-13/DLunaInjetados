import 'package:flutter/material.dart';
import '../services/db_service.dart';
import 'dart:convert';

class ConflitosScreen extends StatefulWidget {
  const ConflitosScreen({super.key});

  @override
  State<ConflitosScreen> createState() => _ConflitosScreenState();
}

class _ConflitosScreenState extends State<ConflitosScreen> {
  List<Map<String, dynamic>> _conflitos = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final db = await DbService.instance.database;
    final maps = await db.query(
      'conflitos',
      where: 'deletado_em IS NULL',
      orderBy: 'criado_em DESC',
    );
    if (mounted)
      setState(() {
        _conflitos = maps;
        _carregando = false;
      });
  }

  Future<void> _resolver(String conflitoId, String acao) async {
    final db = await DbService.instance.database;
    final conflito = _conflitos.firstWhere((c) => c['id'] == conflitoId);
    final tabela = conflito['tabela'] as String;
    final registroId = conflito['registro_id'] as String;
    final valorLocal = conflito['valor_local'] as String?;
    final valorNuvem = conflito['valor_nuvem'] as String?;

    if (acao == 'ignorar') {
      // Apenas remove o conflito sem aplicar nada
      await db.update(
        'conflitos',
        {'deletado_em': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [conflitoId],
      );
      _carregar();
      return;
    }

    Map<String, dynamic> dados;
    if (acao == 'manter_local' && valorLocal != null) {
      dados = Map<String, dynamic>.from(jsonDecode(valorLocal));
    } else if (acao == 'manter_nuvem' && valorNuvem != null) {
      dados = Map<String, dynamic>.from(jsonDecode(valorNuvem));
    } else {
      // Se não tem dados para a opção escolhida, apenas remove o conflito
      await db.update(
        'conflitos',
        {'deletado_em': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [conflitoId],
      );
      _carregar();
      return;
    }

    // Aplica a escolha localmente
    dados['sincronizado'] = 1;
    dados['atualizado_em'] = DateTime.now().millisecondsSinceEpoch;

    await db.update(
      tabela,
      dados,
      where: 'id = ?',
      whereArgs: [registroId],
    );

    // Remove o conflito
    await db.update(
      'conflitos',
      {'deletado_em': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [conflitoId],
    );

    _carregar();
  }

  String _nomeTabela(String tabela) {
    switch (tabela) {
      case 'injetoras':
        return 'Injetora';
      case 'modelos_sapato':
        return 'Modelo';
      case 'dosagens':
        return 'Dosagem';
      case 'historico':
        return 'Histórico';
      default:
        return tabela;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_conflitos.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Conflitos de sincronização')),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.sync, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text('Sem conflitos pendentes', style: TextStyle(fontSize: 18)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Conflitos de sincronização')),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _conflitos.length,
        itemBuilder: (context, index) {
          final c = _conflitos[index];
          final tabela = _nomeTabela(c['tabela'] as String);
          final registroId = c['registro_id'] as String;
          final valorLocal = c['valor_local'] as String?;
          final valorNuvem = c['valor_nuvem'] as String?;

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Chip(
                        label: Text(tabela),
                        backgroundColor: Colors.orange.shade100,
                      ),
                      const Spacer(),
                      Text(
                        'ID: $registroId',
                        style:
                            const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (valorLocal != null)
                    _versaoCard('Versão local', valorLocal, Colors.blue),
                  if (valorNuvem != null)
                    _versaoCard('Versão na nuvem', valorNuvem, Colors.green),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (valorLocal != null)
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () =>
                                _resolver(c['id'] as String, 'manter_local'),
                            icon: const Icon(Icons.device_unknown, size: 18),
                            label: const Text('Manter local'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              foregroundColor:
                                  Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      if (valorNuvem != null)
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () =>
                                _resolver(c['id'] as String, 'manter_nuvem'),
                            icon: const Icon(Icons.cloud, size: 18),
                            label: const Text('Manter nuvem'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              foregroundColor:
                                  Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _resolver(c['id'] as String, 'ignorar'),
                          icon: const Icon(Icons.close, size: 18),
                          label: const Text('Ignorar'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _versaoCard(String titulo, String json, MaterialColor cor) {
    Map<String, dynamic> dados;
    try {
      dados = jsonDecode(json);
    } catch (_) {
      dados = {'_erro': 'Não foi possível decodificar'};
    }

    final linhas = <Widget>[];
    dados.forEach((chave, valor) {
      if (chave == 'sincronizado' || chave == 'deletado_em') return;
      linhas.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            '$chave: $valor',
            style: const TextStyle(fontSize: 13),
          ),
        ),
      );
    });

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: cor.shade50,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: cor.shade800,
                    fontSize: 13)),
            const SizedBox(height: 6),
            ...linhas,
          ],
        ),
      ),
    );
  }
}
