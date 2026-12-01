import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/parametro.dart';
import '../config/unidades.dart';
import '../services/sync_service.dart';
import '../widgets/numeracao_badge.dart';
import 'editar_parametro_screen.dart';
import 'cadastro_calcado_screen.dart';

class CalcadosDoModeloScreen extends StatefulWidget {
  final Injetora? injetora;
  final ModeloSapato modelo;

  const CalcadosDoModeloScreen({
    super.key,
    this.injetora,
    required this.modelo,
  });

  @override
  State<CalcadosDoModeloScreen> createState() => _CalcadosDoModeloScreenState();
}

class _CalcadosDoModeloScreenState extends State<CalcadosDoModeloScreen> {
  List<Calcado> _calcados = [];
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final calcados =
          await DbService.instance.getCalcadosPorModelo(widget.modelo.id!);
      if (mounted)
        setState(() {
          _calcados = calcados;
          _carregando = false;
        });
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _adicionarCalcado() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CadastroCalcadoScreen(
          modeloId: widget.modelo.id!,
          onSalvo: () {
            if (mounted) {
              _carregar();
              _sincronizarEmBackground();
            }
          },
        ),
      ),
    );
    if (mounted) await _carregar();
  }

  Future<void> _editarParametro(Calcado calcado) async {
    final injetora = widget.injetora;
    if (injetora == null) return;

    final parAtual = await DbService.instance.getParametro(
      injetora.id!,
      calcado.id!,
    );
    if (!mounted) return;
    final resultado = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditarParametroScreen(
          injetora: injetora,
          calcado: calcado,
          modelo: widget.modelo,
          parametroExistente: parAtual,
        ),
      ),
    );
    await _carregar();
    if (resultado == true && mounted) {
      _sincronizarEmBackground();
    }
  }

  Future<void> _editarPeso(Calcado calcado) async {
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CadastroCalcadoScreen(
          modeloId: widget.modelo.id!,
          calcado: calcado,
        ),
      ),
    );
    if (salvo == true && mounted) {
      await _carregar();
      _sincronizarEmBackground();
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
              'Dados salvos no aparelho; sincronização pendente: '
              '${resultado['mensagem']}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Dados salvos no aparelho; erro ao sincronizar: $e',
            ),
          ),
        );
      }
    }
  }

  String _formatar(double? v) {
    if (v == null) return '-';
    return v == v.toInt() ? v.toInt().toString() : v.toStringAsFixed(2);
  }

  Widget _itemCalcado(Calcado calcado) {
    final injetora = widget.injetora;
    if (injetora == null) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ListTile(
          leading: NumeracaoBadge(
            numeracao: calcado.numeracao,
            cor: Theme.of(context).colorScheme.primary,
          ),
          title: Text(
            'Numeração ${calcado.numeracao}',
            style: const TextStyle(fontSize: 17),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                calcado.pesoGramas == null
                    ? 'Peso do calçado: não informado'
                    : 'Peso do calçado: ${_formatar(calcado.pesoGramas)} g',
              ),
              if (calcado.observacoes?.isNotEmpty == true)
                Text(calcado.observacoes!),
            ],
          ),
          trailing: IconButton(
            tooltip: 'Editar peso do calçado',
            icon: const Icon(Icons.scale),
            onPressed: () => _editarPeso(calcado),
          ),
          onTap: () => _editarPeso(calcado),
        ),
      );
    }

    return FutureBuilder<Parametro?>(
      future: DbService.instance.getParametro(injetora.id!, calcado.id!),
      builder: (context, snapshot) {
        final par = snapshot.data;
        final observacao = par?.observacao;
        final dosagem = par?.dosagemGramas;
        final fluxo = par?.fluxo;
        final pressao = par?.pressao;
        final temDosagem = dosagem != null && dosagem > 0;
        final temFluxo = fluxo != null && fluxo > 0;
        final temPressao = pressao != null && pressao > 0;
        final completo = temDosagem && temFluxo && temPressao;
        final corStatus = completo ? Colors.green : Colors.orange;
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: ListTile(
            leading: NumeracaoBadge(
              numeracao: calcado.numeracao,
              cor: corStatus,
            ),
            title: Text(
              'Calçado ${calcado.numeracao}',
              style: const TextStyle(fontSize: 17),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  calcado.pesoGramas == null
                      ? 'Peso do calçado: não informado'
                      : 'Peso do calçado: ${_formatar(calcado.pesoGramas)} g',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Row(
                  children: [
                    const Icon(Icons.fitness_center,
                        size: 16, color: Color(0xFFF57C00)),
                    const SizedBox(width: 6),
                    Text(
                      'Dosagem: ${_formatar(dosagem)} ${Unidades.dosagem}',
                      style: TextStyle(
                          color: temDosagem
                              ? Colors.grey
                              : Colors.orange.shade700),
                    ),
                    const SizedBox(width: 16),
                    const Icon(Icons.water_drop,
                        size: 16, color: Color(0xFF2E7D32)),
                    const SizedBox(width: 6),
                    Text(
                      'Fluxo: ${_formatar(fluxo)} ${Unidades.fluxo}',
                      style: TextStyle(
                          color:
                              temFluxo ? Colors.grey : Colors.green.shade700),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Icon(Icons.speed, size: 16, color: Color(0xFF1F6FEB)),
                    const SizedBox(width: 6),
                    Text(
                      'Pressão: ${_formatar(pressao)} ${Unidades.pressao}',
                      style: TextStyle(
                          color:
                              temPressao ? Colors.grey : Colors.blue.shade700),
                    ),
                    if (par?.tempoCicloSegundos != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 16),
                        child: Text(
                          '| ${par?.tempoCicloSegundos}s',
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                  ],
                ),
                if (observacao != null && observacao.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(observacao),
                  ),
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.edit, color: Color(0xFF1F6FEB)),
              onPressed: () => _editarParametro(calcado),
            ),
            onTap: () => _editarParametro(calcado),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.modelo.nome} - '
          '${widget.injetora == null ? 'Numerações' : 'Calçados'}',
        ),
      ),
      body: _calcados.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.checkroom, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text('Nenhum calçado cadastrado para este modelo'),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _calcados.length,
              itemBuilder: (context, index) {
                return _itemCalcado(_calcados[index]);
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _adicionarCalcado,
        icon: const Icon(Icons.add),
        label: const Text('Adicionar numeração'),
      ),
    );
  }
}
