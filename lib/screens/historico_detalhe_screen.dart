import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/historico.dart';

/// Tela cheia com todos os detalhes de uma alteração do histórico.
class HistoricoDetalheScreen extends StatelessWidget {
  final RegistroHistorico registro;

  const HistoricoDetalheScreen({super.key, required this.registro});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final cor = _corTipo(context, registro.tipo);
    final paresAntigos = _pares(registro.valorAntigo);
    final paresNovos = _pares(registro.valorNovo);
    final podeCompararCampos =
        paresAntigos != null &&
        paresNovos != null &&
        (paresAntigos.isNotEmpty || paresNovos.isNotEmpty);

    return Scaffold(
      appBar: AppBar(title: const Text('Detalhe da alteração')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: cor.withValues(alpha: 0.14),
                    child: Icon(_iconeTipo(registro.tipo), color: cor),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _rotuloCampo(registro.campo),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_rotuloTabela(registro.tabela)} · '
                          '${_rotuloTipo(registro.tipo)}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: cores.onSurfaceVariant),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _formatarData(registro.dataHora),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cores.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (registro.contexto != null &&
              registro.contexto!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.place_outlined,
                  color: cores.onSurfaceVariant,
                ),
                title: const Text('Onde aconteceu'),
                subtitle: Text(registro.contexto!),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.compare_arrows_rounded, color: cor, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'O que mudou',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (podeCompararCampos)
                    _comparacaoPorCampos(context, paresAntigos, paresNovos)
                  else
                    _comparacaoTexto(context),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: cores.onSurfaceVariant,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Detalhes do registro',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _linhaDetalhe(context, 'Feito por', registro.nomeUsuario),
                  _linhaDetalhe(context, 'Tipo', _rotuloTipo(registro.tipo)),
                  _linhaDetalhe(
                    context,
                    'Tabela',
                    _rotuloTabela(registro.tabela),
                  ),
                  _linhaDetalhe(context, 'Campo', _rotuloCampo(registro.campo)),
                  _linhaDetalhe(context, 'Data', _formatarDataCompleta()),
                  if (registro.registroId.isNotEmpty)
                    _linhaDetalhe(
                      context,
                      'ID do registro',
                      registro.registroId,
                      selecionavel: true,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _comparacaoPorCampos(
    BuildContext context,
    Map<String, String> antigos,
    Map<String, String> novos,
  ) {
    final cores = Theme.of(context).colorScheme;
    final chaves = <String>{...antigos.keys, ...novos.keys}.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final chave in chaves)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cores.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cores.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _rotuloCampo(chave),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cores.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _valorComparado(context, antigos[chave], novos[chave]),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _valorComparado(BuildContext context, String? antes, String? depois) {
    final cores = Theme.of(context).colorScheme;
    final mudou = antes != depois;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Antes',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: cores.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                antes ?? '—',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: cores.error,
                  decoration: mudou ? TextDecoration.lineThrough : null,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          child: Icon(
            Icons.arrow_forward_rounded,
            size: 18,
            color: cores.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Depois',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: cores.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                depois ?? '—',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: cores.secondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _comparacaoTexto(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _blocoValor(
          context,
          titulo: 'Antes',
          valor: registro.valorAntigo,
          cor: Theme.of(context).colorScheme.error,
          icone: Icons.remove_circle_outline_rounded,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Icon(
            Icons.arrow_downward_rounded,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        _blocoValor(
          context,
          titulo: 'Depois',
          valor: registro.valorNovo,
          cor: Theme.of(context).colorScheme.secondary,
          icone: Icons.add_circle_outline_rounded,
        ),
      ],
    );
  }

  Widget _blocoValor(
    BuildContext context, {
    required String titulo,
    required String? valor,
    required Color cor,
    required IconData icone,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, size: 16, color: cor),
              const SizedBox(width: 6),
              Text(
                titulo,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: cor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            valor == null || valor.trim().isEmpty ? '—' : valor,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }

  Widget _linhaDetalhe(
    BuildContext context,
    String rotulo,
    String valor, {
    bool selecionavel = false,
  }) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              rotulo,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: cores.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: selecionavel
                ? SelectableText(
                    valor,
                    style: Theme.of(context).textTheme.bodyMedium,
                  )
                : Text(
                    valor.isEmpty ? '—' : valor,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
          ),
        ],
      ),
    );
  }

  Map<String, String>? _pares(String? texto) {
    if (texto == null || !texto.contains('=')) return null;
    final pares = <String, String>{};
    for (final parte in texto.split(',')) {
      final separador = parte.indexOf('=');
      if (separador <= 0) return null;
      final chave = parte.substring(0, separador).trim();
      final valor = parte.substring(separador + 1).trim();
      if (chave.isEmpty) return null;
      pares[chave] = valor;
    }
    return pares.isEmpty ? null : pares;
  }

  String _formatarData(DateTime data) {
    return DateFormat("dd/MM/yyyy 'às' HH:mm", 'pt_BR').format(data);
  }

  String _formatarDataCompleta() {
    return DateFormat(
      "dd/MM/yyyy 'às' HH:mm:ss",
      'pt_BR',
    ).format(registro.dataHora);
  }

  String _rotuloTipo(String tipo) {
    return switch (tipo) {
      'injetora' => 'Injetora',
      'modelo' => 'Modelo',
      'calcado' => 'Calçado',
      'parametro' => 'Parâmetro',
      'material' => 'Material',
      _ => 'Registro',
    };
  }

  IconData _iconeTipo(String tipo) {
    return switch (tipo) {
      'injetora' => Icons.precision_manufacturing_rounded,
      'modelo' => Icons.checkroom_rounded,
      'calcado' => Icons.straighten_rounded,
      'parametro' => Icons.tune_rounded,
      'material' => Icons.science_rounded,
      _ => Icons.history_rounded,
    };
  }

  Color _corTipo(BuildContext context, String tipo) {
    final cores = Theme.of(context).colorScheme;
    return switch (tipo) {
      'injetora' => cores.primary,
      'modelo' => cores.secondary,
      'calcado' => cores.tertiary,
      'parametro' => cores.error,
      'material' => cores.tertiary,
      _ => cores.onSurfaceVariant,
    };
  }

  String _rotuloTabela(String tabela) {
    return switch (tabela) {
      'injetoras' => 'Injetora',
      'modelos_sapato' => 'Modelo de calçado',
      'calcados' => 'Calçado',
      'parametros' => 'Parâmetro',
      'materiais' => 'Material',
      'injetora_modelos' => 'Vínculo máquina/modelo',
      'aquecimentos_modelo' => 'Aquecimento',
      'configuracoes_injecao' => 'Configuração de injeção',
      'configuracao_geral' => 'Configuração geral',
      'matriz_qualidade' => 'Matriz de qualidade',
      'matrizes' => 'Matriz',
      'observacoes' => 'Anotação',
      'categorias_material' => 'Categoria de material',
      'subcategorias_material' => 'Subcategoria de material',
      'materias_disponiveis' => 'Matéria disponível',
      _ => _humanizar(tabela),
    };
  }

  String _rotuloCampo(String campo) {
    if (campo.endsWith('_aplicacao_em_lote')) {
      final base = campo.substring(
        0,
        campo.length - '_aplicacao_em_lote'.length,
      );
      return 'Aplicação de ${_rotuloCampo(base).toLowerCase()} em lote';
    }
    return switch (campo) {
      'criacao' => 'Criação do registro',
      'atualizacao' => 'Atualização do registro',
      'exclusao' => 'Exclusão do registro',
      'criacao_ficha' => 'Criação da ficha',
      'exclusao_ficha' => 'Exclusão da ficha',
      'nome' => 'Nome',
      'fabricante_modelo' => 'Fabricante/modelo',
      'observacoes' => 'Observações',
      'pares_por_hora' => 'Pares por hora',
      'codigo' => 'Código',
      'cor' => 'Cor',
      'numeracao' => 'Numeração',
      'peso_gramas' => 'Peso (g)',
      'dosagem' || 'dosagem_gramas' => 'Dosagem (g)',
      'fluxo' => 'Fluxo',
      'pressao' => 'Pressão',
      'tempo_ciclo_segundos' => 'Tempo de ciclo (s)',
      'bico' || 'bico_mm' => 'Bico (mm)',
      'classificacao' => 'Classificação',
      'descricao' => 'Descrição',
      'aquecimento' => 'Aquecimento (°C)',
      'resfriamento' => 'Resfriamento (s)',
      'temperatura_bico' => 'Temperatura do bico (°C)',
      'zona_1' => 'Zona 1 (°C)',
      'zona_2' => 'Zona 2 (°C)',
      'zona_3' => 'Zona 3 (°C)',
      'texto' => 'Texto',
      'tag' => 'Tag',
      'fixado' => 'Fixado',
      'concluido' => 'Concluído',
      'percentual' => 'Percentual',
      _ => _humanizar(campo),
    };
  }

  String _humanizar(String texto) {
    final limpo = texto.replaceAll('_', ' ').trim();
    if (limpo.isEmpty) return '—';
    return limpo[0].toUpperCase() + limpo.substring(1);
  }
}
