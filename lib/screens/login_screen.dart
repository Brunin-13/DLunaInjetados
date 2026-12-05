import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/db_service.dart';
import '../services/perfil_service.dart';

/// Tela de login com e-mail e senha via Supabase Auth.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _senhaController = TextEditingController();
  final _nomeController = TextEditingController();
  bool _entrando = false;
  bool _mostrarCadastro = false;
  bool _lembrarSenha = false;
  bool _mostrarSenha = false;
  String? _erro;

  static const _chaveEmail = 'lembrar_email';
  static const _chaveSenha = 'lembrar_senha';

  // Cofre do sistema: Android Keystore / iOS Keychain / Windows Credential
  // Manager / macOS Keychain. A senha não fica em texto puro no SQLite.
  static const _cofre = FlutterSecureStorage();

  @override
  void initState() {
    super.initState();
    _carregarCredenciaisSalvas();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _senhaController.dispose();
    _nomeController.dispose();
    super.dispose();
  }

  Future<void> _carregarCredenciaisSalvas() async {
    try {
      var email = await _cofre.read(key: _chaveEmail);
      var senha = await _cofre.read(key: _chaveSenha);

      // Migração: versões anteriores gravavam em texto puro no SQLite local.
      // Move para o cofre seguro e apaga a cópia antiga.
      if (email == null || email.isEmpty) {
        final emailAntigo = await DbService.instance.lerConfiguracao(
          _chaveEmail,
        );
        final senhaAntiga = await DbService.instance.lerConfiguracao(
          _chaveSenha,
        );
        if (emailAntigo != null && emailAntigo.isNotEmpty) {
          email = emailAntigo;
          senha = senhaAntiga;
          await _cofre.write(key: _chaveEmail, value: emailAntigo);
          if (senhaAntiga != null) {
            await _cofre.write(key: _chaveSenha, value: senhaAntiga);
          }
          await DbService.instance.excluirConfiguracao(_chaveEmail);
          await DbService.instance.excluirConfiguracao(_chaveSenha);
        }
      }

      if (!mounted) return;
      if (email != null && email.isNotEmpty) {
        _emailController.text = email;
        if (senha != null) _senhaController.text = senha;
        setState(() => _lembrarSenha = senha != null && senha.isNotEmpty);
      }
    } catch (_) {
      // Se o cofre não estiver disponível, o usuário digita normalmente.
    }
  }

  Future<void> _salvarCredenciais(bool lembrar) async {
    try {
      if (lembrar) {
        await _cofre.write(
          key: _chaveEmail,
          value: _emailController.text.trim(),
        );
        await _cofre.write(key: _chaveSenha, value: _senhaController.text);
      } else {
        await _cofre.delete(key: _chaveEmail);
        await _cofre.delete(key: _chaveSenha);
      }
    } catch (_) {
      // Salvar a senha é opcional e não pode impedir o login.
    }
  }

  Future<void> _entrar() async {
    final email = _emailController.text.trim();
    final senha = _senhaController.text;
    final nome = _nomeController.text.trim();
    if (email.isEmpty || senha.isEmpty) {
      setState(() => _erro = 'Informe e-mail e senha.');
      return;
    }
    if (_mostrarCadastro && nome.isEmpty) {
      setState(() => _erro = 'Informe seu nome para aparecer no aplicativo.');
      return;
    }
    setState(() {
      _entrando = true;
      _erro = null;
    });
    try {
      if (_mostrarCadastro) {
        final resposta = await Supabase.instance.client.auth.signUp(
          email: email,
          password: senha,
          data: {'nome': nome},
        );
        // O nome digitado no cadastro é o que aparece no app — nunca o e-mail.
        await DbService.instance.salvarNomeUsuario(nome);
        await PerfilService.salvarNome(nome);
        if (resposta.session == null) {
          // O projeto exige confirmação de e-mail antes do primeiro acesso.
          if (!mounted) return;
          setState(() {
            _erro = 'Conta criada. Confirme o e-mail para entrar.';
            _entrando = false;
            _mostrarCadastro = false;
          });
          return;
        }
      } else {
        await Supabase.instance.client.auth.signInWithPassword(
          email: email,
          password: senha,
        );
        // A tabela `perfis` manda: é onde o administrador ajusta os nomes.
        final nomeRemoto = await PerfilService.sincronizar();
        if (nomeRemoto == null) {
          final nomeLocal = await DbService.instance.getNomeUsuario();
          if (nomeLocal == null || nomeLocal.isEmpty) {
            // Conta antiga sem perfil: usa o prefixo do e-mail como provisório
            // e cria a linha para o administrador corrigir depois.
            final provisorio = email.split('@').first;
            await DbService.instance.salvarNomeUsuario(provisorio);
            await PerfilService.salvarNome(provisorio);
          }
        }
      }
      await _salvarCredenciais(_lembrarSenha);
      if (!mounted) return;
      // O AppRouter escuta o login e troca para a Home automaticamente.
      setState(() => _entrando = false);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.message;
        _entrando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível entrar: $e';
        _entrando = false;
      });
    }
  }

  Future<void> _abrirRedefinirSenha() async {
    final alterou = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _RedefinirSenhaDialog(emailInicial: _emailController.text.trim()),
    );
    if (alterou == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Senha alterada. Entre com a nova senha.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final modoCadastro = _mostrarCadastro;
    final escuro = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: escuro
                ? [const Color(0xFF0E1720), const Color(0xFF13252F)]
                : [const Color(0xFFE8F1F5), const Color(0xFFF7FAFC)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [cores.primary, cores.secondary],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: cores.primary.withValues(alpha: 0.25),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Image.asset(
                            'assets/images/factory_branco.png',
                            fit: BoxFit.contain,
                            semanticLabel: 'Fábrica',
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        modoCadastro ? 'Criar conta' : 'Bem-vindo',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        modoCadastro
                            ? 'Cadastre-se para acessar o DLuna Calçados.'
                            : 'Faça login para acessar seus dados.',
                        style: TextStyle(color: cores.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      if (modoCadastro) ...[
                        TextField(
                          controller: _nomeController,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          maxLength: 30,
                          decoration: const InputDecoration(
                            labelText: 'Seu nome',
                            helperText:
                                'É o nome que aparece nas anotações e registros',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          labelText: 'E-mail',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _senhaController,
                        obscureText: !_mostrarSenha,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _entrando ? null : _entrar(),
                        decoration: InputDecoration(
                          labelText: 'Senha',
                          prefixIcon: const Icon(Icons.lock_outlined),
                          suffixIcon: IconButton(
                            tooltip: _mostrarSenha
                                ? 'Ocultar senha'
                                : 'Mostrar senha',
                            onPressed: () =>
                                setState(() => _mostrarSenha = !_mostrarSenha),
                            icon: Icon(
                              _mostrarSenha
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                      ),
                      CheckboxListTile(
                        value: _lembrarSenha,
                        onChanged: _entrando
                            ? null
                            : (valor) => setState(
                                () => _lembrarSenha = valor ?? false,
                              ),
                        title: const Text('Lembrar senha'),
                        subtitle: const Text(
                          'Guardada com segurança neste aparelho',
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _entrando ? null : _abrirRedefinirSenha,
                          child: const Text('Esqueci minha senha'),
                        ),
                      ),
                      if (_erro != null) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cores.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 18,
                                color: cores.onErrorContainer,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _erro!,
                                  style: TextStyle(
                                    color: cores.onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: _entrando ? null : _entrar,
                          child: _entrando
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(modoCadastro ? 'Criar conta' : 'Entrar'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: _entrando
                            ? null
                            : () => setState(
                                () => _mostrarCadastro = !_mostrarCadastro,
                              ),
                        child: Text(
                          modoCadastro
                              ? 'Já tem conta? Entrar'
                              : 'Não tem conta? Criar',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Diálogo de redefinição de senha em duas etapas:
/// 1) envia o código para o e-mail; 2) valida o código e grava a nova senha.
class _RedefinirSenhaDialog extends StatefulWidget {
  final String emailInicial;

  const _RedefinirSenhaDialog({required this.emailInicial});

  @override
  State<_RedefinirSenhaDialog> createState() => _RedefinirSenhaDialogState();
}

class _RedefinirSenhaDialogState extends State<_RedefinirSenhaDialog> {
  late final TextEditingController _emailController;
  final _codigoController = TextEditingController();
  final _novaSenhaController = TextEditingController();
  int _etapa = 0;
  bool _ocupado = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.emailInicial);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _codigoController.dispose();
    _novaSenhaController.dispose();
    super.dispose();
  }

  Future<void> _enviarCodigo() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _erro = 'Informe o e-mail.');
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (!mounted) return;
      setState(() {
        _etapa = 1;
        _ocupado = false;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.message;
        _ocupado = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível enviar o código: $e';
        _ocupado = false;
      });
    }
  }

  Future<void> _redefinir() async {
    final email = _emailController.text.trim();
    final codigo = _codigoController.text.trim();
    final novaSenha = _novaSenhaController.text;
    if (codigo.isEmpty || novaSenha.isEmpty) {
      setState(() => _erro = 'Informe o código e a nova senha.');
      return;
    }
    if (novaSenha.length < 6) {
      setState(
        () => _erro = 'A nova senha precisa ter pelo menos 6 caracteres.',
      );
      return;
    }
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await Supabase.instance.client.auth.verifyOTP(
        email: email,
        token: codigo,
        type: OtpType.recovery,
      );
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: novaSenha),
      );
      // Encerra a sessão criada pelo código para o usuário entrar com a nova
      // senha (e não cair direto na Home).
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.message;
        _ocupado = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não foi possível redefinir a senha: $e';
        _ocupado = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Redefinir senha'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_etapa == 0) ...[
              const Text(
                'Informe o e-mail da conta. Enviaremos um código para '
                'redefinir a senha.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'E-mail'),
              ),
            ] else ...[
              Text('Enviamos um código para ${_emailController.text.trim()}.'),
              const SizedBox(height: 4),
              Text(
                'Digite o código que aparece no e-mail e escolha a nova senha.',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(color: cores.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _codigoController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Código do e-mail',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _novaSenhaController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Nova senha'),
              ),
            ],
            if (_erro != null) ...[
              const SizedBox(height: 12),
              Text(_erro!, style: TextStyle(color: cores.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _ocupado ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _ocupado
              ? null
              : (_etapa == 0 ? _enviarCodigo : _redefinir),
          child: _ocupado
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_etapa == 0 ? 'Enviar código' : 'Redefinir'),
        ),
      ],
    );
  }
}
