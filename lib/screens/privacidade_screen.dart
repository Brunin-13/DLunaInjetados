import 'package:material_ui/material_ui.dart';

/// Aviso interno de privacidade e uso de dados (LGPD).
///
/// É um texto para a equipe da fábrica, não uma política pública. Explica o
/// que o app guarda, por quê, por quanto tempo e quem consegue ver.
class PrivacidadeScreen extends StatelessWidget {
  const PrivacidadeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final titulo = Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800);
    final corpo = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: cores.onSurfaceVariant, height: 1.5);

    Widget secao(String tituloTexto, String texto, {IconData? icone}) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (icone != null) ...[
                    Icon(icone, size: 20, color: cores.primary),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: Text(tituloTexto, style: titulo)),
                ],
              ),
              const SizedBox(height: 8),
              Text(texto, style: corpo),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Privacidade e dados')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: cores.primaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_rounded, color: cores.primary, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aviso interno de privacidade',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Como o DLuna trata os dados da produção. Vale para '
                        'todos os membros da fábrica.',
                        style: corpo,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          secao(
            'O que é guardado',
            'Nome de exibição da conta, registros de produção (máquinas, '
            'modelos, numerações, materiais, parâmetros e classificações), '
            'anotações do mural, histórico de alterações, votos e comentários, '
            'o identificador do aparelho que acessou a fábrica e o sinal de '
            'presença (status escolhido, último uso e última sincronização).\n\n'
            'Não são coletados localização, contatos, fotos da galeria, '
            'microfone, dados bancários nem publicidade. A foto usada para '
            'importar uma ficha é processada no próprio aparelho e apagada '
            'depois da leitura.',
            icone: Icons.inventory_2_outlined,
          ),
          secao(
            'Para que serve',
            'Manter o controle de produção funcionando, sincronizar os '
            'aparelhos da equipe, registrar quem alterou cada dado (para '
            'aplicar a regra de que só quem adicionou pode excluir), evitar '
            'acesso de aparelhos perdidos e diagnosticar problemas de '
            'armazenamento e sincronização.\n\n'
            'Não usamos os dados para marketing, cobrança, venda a terceiros '
            'ou decisões automatizadas sobre pessoas.',
            icone: Icons.tune_rounded,
          ),
          secao(
            'Por quanto tempo',
            'No aparelho, o histórico fica 30 dias e as anotações 60 dias por '
            'padrão (o administrador pode ajustar em Armazenamento). Registros '
            'excluídos saem do aparelho depois de 30 dias e da nuvem quando a '
            'limpeza é aplicada.\n\n'
            'No servidor, o histórico de alterações é mantido por até 24 meses '
            'e depois é apagado pela rotina de retenção; os registros excluídos '
            'saem da nuvem 30 dias após a exclusão. Os demais dados ficam '
            'enquanto a fábrica precisar deles, e os prazos são aplicados por '
            'rotina de retenção.',
            icone: Icons.schedule_rounded,
          ),
          secao(
            'Quem consegue ver',
            'Somente contas que entraram na fábrica com o código de acesso. '
            'Cada membro vê os dados da produção e os nomes da equipe. O '
            'administrador vê também a lista de membros e de aparelhos e pode '
            'revogar um aparelho perdido. A revogação encerra a sessão daquele '
            'aparelho no servidor: ele deixa de ler e gravar na hora.\n\n'
            'O app usa HTTPS e o banco aplica RLS (cada conta só acessa o que '
            'é membro). A chave pública do app não abre o banco sem login. '
            'Nenhuma senha ou chave administrativa fica dentro do aplicativo.',
            icone: Icons.group_outlined,
          ),
          secao(
            'Acompanhamento da equipe',
            'Para mostrar quem está disponível e quanto cada pessoa mexeu no '
            'aplicativo, o app envia um sinal enquanto está aberto (a cada '
            'minuto) e guarda a última sincronização e a quantidade de '
            'alterações do dia. O status escolhido (disponível, ausente, não '
            'perturbar ou invisível) é visto pela equipe; "invisível" aparece '
            'como offline para os outros membros.\n\n'
            'Esses dados servem só para a rotina de trabalho. Não são usados '
            'para avaliação automática, cobrança ou marketing, e a atividade '
            'mostra apenas o tipo de alteração e o contexto — nunca o texto '
            'que a pessoa digitou.\n\n'
            'As ações do administrador (troca de papel, remoção de membro e '
            'revogação de aparelho) ficam registradas em um log que só '
            'administradores conseguem ler.\n\n'
            'Votos e comentários do mural ficam ligados à conta que os criou. '
            'A equipe vê o nome de quem escreveu, e ninguém consegue votar ou '
            'comentar em nome de outra pessoa.',
            icone: Icons.visibility_outlined,
          ),
          secao(
            'Seus direitos',
            'Você pode consultar e corrigir seu nome em Meu Perfil, pedir ao '
            'administrador a exclusão de dados que não sejam necessários e '
            'saber quais registros foram criados pela sua conta.\n\n'
            'Para dúvidas, pedidos de cópia ou exclusão, fale com o '
            'administrador da fábrica. Ele é o contato responsável pelo '
            'tratamento desses dados neste ambiente.',
            icone: Icons.verified_user_outlined,
          ),
          secao(
            'Cuidados no dia a dia',
            'Use a conta individual (não compartilhe login), mantenha o código '
            'da fábrica em local reservado e avise o administrador se um '
            'celular for perdido, trocado ou emprestado. O aparelho antigo pode '
            'ser revogado em Usuários e aparelhos.\n\n'
            'Evite escrever dados pessoais de clientes ou colegas nas '
            'anotações e observações: o mural é visto por toda a equipe.',
            icone: Icons.lock_outline_rounded,
          ),
          Text(
            'Este aviso é interno e pode ser atualizado quando o app mudar. '
            'A versão publicada junto com o aplicativo é a que vale.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: cores.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
