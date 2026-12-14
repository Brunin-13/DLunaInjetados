import 'package:material_ui/material_ui.dart';
import '../services/db_service.dart';
import '../services/recarga_por_aba.dart';
import '../models/injetora.dart';
import '../utils/haptics.dart';
import '../utils/exclusao.dart';
import '../widgets/esqueleto.dart';
import '../widgets/estado_vazio.dart';
import '../widgets/mensagem_confirmacao.dart';
import 'cadastro_injetora_screen.dart';
import 'injetora_detalhe_screen.dart';

class InjetorasScreen extends StatefulWidget {
  const InjetorasScreen({super.key});

  @override
  State<InjetorasScreen> createState() => _InjetorasScreenState();
}

class _InjetorasScreenState extends State<InjetorasScreen>
    with RecargaAoFicarVisivel<InjetorasScreen> {
  List<Injetora> _injetoras = [];
  bool _carregando = true;
  String _busca = '';
  String? _msgSucesso;

  /// Lista filtrada pela busca (nome da máquina ou fabricante/modelo).
  List<Injetora> get _filtradas {
    final termo = _busca.trim().toLowerCase();
    if (termo.isEmpty) return _injetoras;
    return _injetoras.where((injetora) {
      final nome = injetora.nome.toLowerCase();
      final fabricante = (injetora.fabricanteModelo ?? '').toLowerCase();
      return nome.contains(termo) || fabricante.contains(termo);
    }).toList();
  }

  @override
  int get indiceAba => 2;

  @override
  Future<void> recarregar() => _carregar();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final lista = await DbService.instance.getInjetoras();
    if (mounted) {
      setState(() {
        _injetoras = lista;
        _carregando = false;
      });
    }
  }

  Future<void> _excluirInjetora(Injetora injetora) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'injetoras',
      id: injetora.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir injetora'),
        content: Text(
          'Tem certeza que deseja excluir "${injetora.nome}"?\n\nTodos os modelos vinculados e parâmetros também serão removidos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await Haptico.medio();
      await DbService.instance.excluirInjetora(injetora.id!);
      _carregar();
      setState(() => _msgSucesso = 'Injetora excluída');
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) setState(() => _msgSucesso = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (_msgSucesso != null) MensagemConfirmacao(mensagem: _msgSucesso!),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Equipamentos',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Máquinas cadastradas na produção',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Chip(
                avatar: const Icon(
                  Icons.precision_manufacturing_outlined,
                  size: 17,
                ),
                label: Text('${_injetoras.length}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: TextField(
            onChanged: (valor) => setState(() => _busca = valor),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Buscar máquina ou fabricante',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _busca.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () => setState(() => _busca = ''),
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Expanded(
          child: _carregando
              ? const EsqueletoLista()
              : _injetoras.isEmpty
              ? EstadoVazio(
                  icone: Icons.precision_manufacturing_rounded,
                  titulo: 'Nenhuma injetora cadastrada',
                  mensagem:
                      'Cadastre a primeira máquina para começar a registrar '
                      'a produção.',
                  rotuloAcao: 'Adicionar injetora',
                  iconeAcao: Icons.add_rounded,
                  onAcao: () async {
                    final salvou = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CadastroInjetoraScreen(),
                      ),
                    );
                    if (salvou == true) await _carregar();
                  },
                )
              : _filtradas.isEmpty
              ? EstadoVazio(
                  icone: Icons.search_off_rounded,
                  titulo: 'Nenhuma máquina encontrada',
                  mensagem:
                      'Nada corresponde a "${_busca.trim()}". Tente outro '
                      'nome ou limpe a busca.',
                  rotuloAcao: 'Limpar busca',
                  iconeAcao: Icons.close_rounded,
                  onAcao: () => setState(() => _busca = ''),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _filtradas.length,
                  itemBuilder: (context, index) {
                    final inv = _filtradas[index];
                    return _itemInjetora(inv);
                  },
                ),
        ),
      ],
    );
  }

  Widget _itemInjetora(Injetora inv) {
    return FutureBuilder<int>(
      future: DbService.instance.contarModelosPorInjetora(inv.id!),
      builder: (context, snapshot) {
        final qtdModelos = snapshot.data ?? 0;
        final cores = Theme.of(context).colorScheme;
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: CircleAvatar(
              backgroundColor: cores.primaryContainer,
              foregroundColor: cores.onPrimaryContainer,
              child: const Icon(Icons.precision_manufacturing_rounded),
            ),
            title: Text(
              inv.nome,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (inv.fabricanteModelo != null &&
                    inv.fabricanteModelo!.isNotEmpty)
                  Text('${inv.fabricanteModelo}'),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.checkroom_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$qtdModelos modelo(s) vinculado(s)',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Editar ${inv.nome}',
                  icon: Icon(Icons.edit_rounded, color: cores.primary),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CadastroInjetoraScreen(injetora: inv),
                    ),
                  ).then((_) => _carregar()),
                ),
                IconButton(
                  tooltip: 'Excluir ${inv.nome}',
                  icon: Icon(Icons.delete_rounded, color: cores.error),
                  onPressed: () => _excluirInjetora(inv),
                ),
              ],
            ),
            onTap: () => _abrirInjetora(inv),
          ),
        );
      },
    );
  }

  Future<void> _abrirInjetora(Injetora injetora) async {
    try {
      await DbService.instance.registrarAberturaInjetora(injetora.id!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível registrar o acesso: $e')),
        );
      }
    }
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => InjetoraDetalheScreen(injetora: injetora),
      ),
    );
  }
}
