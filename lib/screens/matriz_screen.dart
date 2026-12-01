import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../utils/matriz_numeracao_sort.dart';

class _GrupoMatriz {
  final List<Map<String, dynamic>> registros;

  const _GrupoMatriz(this.registros);

  Map<String, dynamic> get principal => registros.first;
}

class MatrizScreen extends StatefulWidget {
  const MatrizScreen({super.key});

  @override
  State<MatrizScreen> createState() => _MatrizScreenState();
}

class _MatrizScreenState extends State<MatrizScreen> {
  List<Map<String, dynamic>> _registros = [];
  bool _carregando = true;
  String _busca = '';
  String _filtro = 'Todos';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final db = await DbService.instance.database;
      final registros = await db.rawQuery('''
        SELECT r.*, i.nome AS injetora_nome,
               m.nome AS modelo_nome, c.numeracao AS numeracao
        FROM matriz_qualidade r
        JOIN injetoras i ON i.id = r.injetora_id
        JOIN modelos_sapato m ON m.id = r.modelo_id
        JOIN calcados c ON c.id = r.calcado_id
        WHERE r.deletado_em IS NULL
        ORDER BY r.criado_em DESC
      ''');
      if (mounted) {
        setState(() {
          _registros = registros;
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _carregando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar a Matriz: $e')),
        );
      }
    }
  }

  List<_GrupoMatriz> get _gruposFiltrados {
    final termo = _busca.trim().toLowerCase();
    final grupos = <String, List<Map<String, dynamic>>>{};
    for (final registro in _registros) {
      final chave = '${registro['injetora_id']}|'
          '${registro['modelo_id']}|${registro['calcado_id']}';
      grupos.putIfAbsent(chave, () => []).add(registro);
    }

    final resultado = grupos.values
        .where((registros) {
          if (_filtro != 'Todos' &&
              !registros.any((r) => r['classificacao'] == _filtro)) {
            return false;
          }
          if (termo.isEmpty) return true;
          return registros.any((registro) {
            final campos = [
              registro['injetora_nome'],
              registro['modelo_nome'],
              registro['numeracao'],
              registro['descricao'],
              registro['nome_usuario'],
            ];
            return campos.any(
              (campo) =>
                  (campo?.toString().toLowerCase() ?? '').contains(termo),
            );
          });
        })
        .map(_GrupoMatriz.new)
        .toList();

    resultado.sort((a, b) {
      final primeiro = a.principal;
      final segundo = b.principal;
      final comparacaoInjetora = (primeiro['injetora_nome'] as String)
          .toLowerCase()
          .compareTo((segundo['injetora_nome'] as String).toLowerCase());
      if (comparacaoInjetora != 0) return comparacaoInjetora;

      final comparacaoModelo = (primeiro['modelo_nome'] as String)
          .toLowerCase()
          .compareTo((segundo['modelo_nome'] as String).toLowerCase());
      if (comparacaoModelo != 0) return comparacaoModelo;

      return compararNumeracaoMatriz(
        primeiro['numeracao']?.toString() ?? '',
        segundo['numeracao']?.toString() ?? '',
      );
    });
    return resultado;
  }

  Color _corClassificacao(String classificacao) {
    switch (classificacao) {
      case 'Aprovada':
        return Colors.green;
      case 'Precisa de ajuste':
        return Colors.orange;
      case 'Refugo':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _iconeClassificacao(String classificacao) {
    switch (classificacao) {
      case 'Aprovada':
        return Icons.check_circle;
      case 'Precisa de ajuste':
        return Icons.build_circle;
      case 'Refugo':
        return Icons.cancel;
      default:
        return Icons.help;
    }
  }

  Future<bool> _excluir(Map<String, dynamic> registro) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover classificação'),
        content: const Text(
          'Deseja remover este registro da Matriz? A exclusão será sincronizada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text(
              'Remover',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return false;
    try {
      await DbService.instance.excluirRegistroMatriz(registro['id'] as String);
      await _carregar();
      _sincronizarEmBackground();
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao remover classificação: $e')),
        );
      }
      return false;
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;
      final resultado =
          await SyncService.instance.sincronizar(nomeUsuario: nome);
      if (mounted && resultado['sucesso'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Registro salvo no aparelho; sincronização pendente: '
              '${resultado['mensagem']}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao sincronizar Matriz: $e')),
        );
      }
    }
  }

  int _contar(List<Map<String, dynamic>> registros, String classificacao) {
    return registros
        .where((registro) => registro['classificacao'] == classificacao)
        .length;
  }

  Future<void> _mostrarRegistros(_GrupoMatriz grupo) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '${grupo.principal['modelo_nome']} · '
                  'Numeração ${grupo.principal['numeracao']}',
                  style: Theme.of(context).textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: grupo.registros.length,
                  itemBuilder: (context, index) {
                    final registro = grupo.registros[index];
                    final classificacao =
                        registro['classificacao'] as String? ?? '';
                    final data = DateTime.fromMillisecondsSinceEpoch(
                      registro['criado_em'] as int? ?? 0,
                    );
                    return ListTile(
                      leading: Icon(
                        _iconeClassificacao(classificacao),
                        color: _corClassificacao(classificacao),
                      ),
                      title: Text(classificacao),
                      subtitle: Text(
                        '${DateFormat('dd/MM HH:mm').format(data)}'
                        '${(registro['nome_usuario'] as String?)?.isNotEmpty == true ? ' · ${registro['nome_usuario']}' : ''}'
                        '${(registro['descricao'] as String?)?.isNotEmpty == true ? '\n${registro['descricao']}' : ''}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remover classificação',
                        icon:
                            const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () async {
                          if (await _excluir(registro) && context.mounted) {
                            Navigator.pop(context);
                          }
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _celulaMatriz(String titulo, int quantidade, Color cor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: cor.withAlpha(24),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              '$quantidade',
              style: TextStyle(
                color: cor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              titulo,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: cor, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grupos = _gruposFiltrados;
    final aprovadas =
        _registros.where((r) => r['classificacao'] == 'Aprovada').length;
    final ajustes = _registros
        .where((r) => r['classificacao'] == 'Precisa de ajuste')
        .length;
    final refugos =
        _registros.where((r) => r['classificacao'] == 'Refugo').length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            onChanged: (valor) => setState(() => _busca = valor),
            decoration: InputDecoration(
              hintText: 'Buscar máquina, modelo, numeração ou descrição',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            children: [
              _filtroChip('Todos', _registros.length),
              _filtroChip('Aprovada', aprovadas),
              _filtroChip('Precisa de ajuste', ajustes),
              _filtroChip('Refugo', refugos),
            ],
          ),
        ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : grupos.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _registros.isEmpty
                              ? 'Nenhuma peça classificada ainda.'
                              : 'Nenhum registro corresponde à busca ou filtro.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _carregar,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                        itemCount: grupos.length,
                        itemBuilder: (context, index) {
                          final grupo = grupos[index];
                          final principal = grupo.principal;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _mostrarRegistros(grupo),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${principal['injetora_nome']} · '
                                      '${principal['modelo_nome']}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Numeração ${principal['numeracao']}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium,
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        _celulaMatriz(
                                          'Aprovada',
                                          _contar(grupo.registros, 'Aprovada'),
                                          _corClassificacao('Aprovada'),
                                        ),
                                        const SizedBox(width: 8),
                                        _celulaMatriz(
                                          'Ajuste',
                                          _contar(
                                            grupo.registros,
                                            'Precisa de ajuste',
                                          ),
                                          _corClassificacao(
                                            'Precisa de ajuste',
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        _celulaMatriz(
                                          'Refugo',
                                          _contar(grupo.registros, 'Refugo'),
                                          _corClassificacao('Refugo'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _filtroChip(String valor, int quantidade) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text('$valor ($quantidade)'),
        selected: _filtro == valor,
        onSelected: (selecionado) {
          if (selecionado) setState(() => _filtro = valor);
        },
      ),
    );
  }
}
