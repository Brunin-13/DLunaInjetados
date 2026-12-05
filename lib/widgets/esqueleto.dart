import 'package:material_ui/material_ui.dart';

/// Bloco cinza animado usado enquanto uma lista carrega.
///
/// A animação é uma faixa de luz passando da esquerda para a direita, o que dá
/// a sensação de conteúdo "chegando" em vez de uma tela travada.
class Esqueleto extends StatefulWidget {
  final double? width;
  final double height;
  final double raio;

  const Esqueleto({super.key, this.width, this.height = 14, this.raio = 8});

  @override
  State<Esqueleto> createState() => _EsqueletoState();
}

class _EsqueletoState extends State<Esqueleto>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respeita a opção "reduzir animações" do sistema: nesse caso o bloco
    // fica estático, sem o brilho passando.
    final semAnimacao = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (semAnimacao) {
      _controle.stop();
      _controle.value = 0.5;
    } else if (!_controle.isAnimating) {
      _controle.repeat();
    }
  }

  @override
  void dispose() {
    _controle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final base = escuro ? const Color(0xFF243441) : const Color(0xFFE9EEF4);
    final brilho = escuro ? const Color(0xFF33475A) : const Color(0xFFF7FAFD);

    return AnimatedBuilder(
      animation: _controle,
      builder: (context, _) {
        final deslocamento = _controle.value * 2 - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.raio),
            gradient: LinearGradient(
              begin: Alignment(-1 + deslocamento, 0),
              end: Alignment(1 + deslocamento, 0),
              colors: [base, brilho, base],
              stops: const [0.25, 0.5, 0.75],
            ),
          ),
        );
      },
    );
  }
}

/// Lista de cartões "fantasma" exibida durante o carregamento.
///
/// Evita o `CircularProgressIndicator` centralizado: o usuário já vê o formato
/// da lista que vai aparecer, então a troca de tela fica bem menos brusca.
class EsqueletoLista extends StatelessWidget {
  final int quantidade;
  final bool comAvatar;
  final EdgeInsets padding;

  const EsqueletoLista({
    super.key,
    this.quantidade = 5,
    this.comAvatar = true,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Carregando conteúdo',
      child: ListView.builder(
        padding: padding,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: quantidade,
        itemBuilder: (context, index) {
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: Row(
                children: [
                  if (comAvatar) ...[
                    const Esqueleto(width: 44, height: 44, raio: 22),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Esqueleto(width: index.isEven ? 180 : 140, height: 15),
                        const SizedBox(height: 9),
                        Esqueleto(width: index.isEven ? 120 : 200, height: 11),
                        const SizedBox(height: 7),
                        Esqueleto(width: index.isEven ? 90 : 150, height: 11),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Esqueleto(width: 24, height: 24, raio: 6),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Esqueleto do cabeçalho de resumo (usado no painel inicial).
class EsqueletoPainel extends StatelessWidget {
  const EsqueletoPainel({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        const Esqueleto(height: 130, raio: 24),
        const SizedBox(height: 16),
        Row(
          children: [
            for (var i = 0; i < 2; i++) ...[
              const Expanded(child: Esqueleto(height: 96, raio: 18)),
              if (i == 0) const SizedBox(width: 12),
            ],
          ],
        ),
        const SizedBox(height: 16),
        const Esqueleto(height: 58, raio: 16),
        const SizedBox(height: 12),
        const Esqueleto(height: 58, raio: 16),
        const SizedBox(height: 24),
        const Esqueleto(height: 160, raio: 18),
      ],
    );
  }
}
