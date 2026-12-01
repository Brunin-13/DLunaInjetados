import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../models/modelo_sapato.dart';
import '../widgets/mensagem_confirmacao.dart';
import 'cadastro_modelo_screen.dart';
import 'calcados_do_modelo_screen.dart';
import 'importar_configuracao_screen.dart';

class ModelosScreen extends StatefulWidget {
  const ModelosScreen({super.key});

  @override
  State<ModelosScreen> createState() => _ModelosScreenState();
}

class _ModelosScreenState extends State<ModelosScreen> {
  List<ModeloSapato> _modelos = [];
  bool _carregando = true;
  String _busca = '';
  String? _msgSucesso;
  bool get _suportaImportacaoPorImagem =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    final lista = await DbService.instance.getModelos(busca: _busca);
    if (mounted)
      setState(() {
        _modelos = lista;
        _carregando = false;
      });
  }

  Future<void> _excluirModelo(ModeloSapato modelo) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir modelo'),
        content: Text(
          'Tem certeza que deseja excluir "${modelo.nome}"?\n\nTodas as dosagens vinculadas também serão removidas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Excluir', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await DbService.instance.excluirModelo(modelo.id!);
      _carregar();
      setState(() => _msgSucesso = 'Modelo excluído');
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
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (valor) {
              setState(() => _busca = valor);
              _carregar();
            },
            style: const TextStyle(fontSize: 18),
            decoration: InputDecoration(
              labelText: 'Buscar modelo por nome ou código',
              hintText: 'Ex: Tênis 42 ou ABC-123',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 18,
              ),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        if (_suportaImportacaoPorImagem)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final importado = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ImportarConfiguracaoScreen(),
                    ),
                  );
                  if (importado == true && mounted) {
                    await _carregar();
                  }
                },
                icon: const Icon(Icons.document_scanner),
                label: const Text('Ler caderno ou imagem'),
              ),
            ),
          ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _modelos.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.checkroom, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('Nenhum modelo cadastrado'),
                      Text(
                        'Toque em "+" para adicionar',
                        style: TextStyle(color: Colors.grey),
                      ),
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
                        leading: const CircleAvatar(
                          child: Icon(Icons.checkroom),
                        ),
                        title: Text(
                          mod.nome,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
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
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.edit,
                                color: Color(0xFF1F6FEB),
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      CadastroModeloScreen(modelo: mod),
                                ),
                              ).then((_) => _carregar()),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _excluirModelo(mod),
                            ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CalcadosDoModeloScreen(modelo: mod),
                          ),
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
