import 'package:material_ui/material_ui.dart';

import '../../core/constants/auth_settings.dart';
import '../../models/app_user.dart';
import '../../services/auth/auth_exception.dart';
import '../../services/auth/auth_service.dart';
import '../../services/api/mma_service.dart';
import '../../services/betting/credit_service.dart';
import '../../services/betting/betting_service.dart';
import '../../services/betting/fight_result_service.dart';
import '../../services/ranking_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/buttons/app_primary_button.dart';
import '../../widgets/inputs/app_text_field.dart';
import '../main_navigation_shell.dart';

/// Cria uma conta de usuário com créditos simulados e sem papel administrativo.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    required this.authService,
    required this.creditService,
    required this.bettingService,
    required this.mmaService,
    required this.rankingService,
    required this.themeService,
    this.fightResultService,
    super.key,
  });

  final AuthService authService;
  final CreditService creditService;
  final BettingService bettingService;
  final MmaService mmaService;
  final RankingService rankingService;
  final ThemeService themeService;
  final FightResultService? fightResultService;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final user = await widget.authService.register(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        confirmPassword: _confirmPasswordController.text,
      );
      if (mounted) _showSession(user);
    } on AuthException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSession(AppUser user) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => MainNavigationShell(
          authService: widget.authService,
          creditService: widget.creditService,
          bettingService: widget.bettingService,
          mmaService: widget.mmaService,
          rankingService: widget.rankingService,
          fightResultService: widget.fightResultService,
          themeService: widget.themeService,
          user: user,
        ),
      ),
      (_) => false,
    );
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Informe seu e-mail.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Informe um e-mail válido.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Informe uma senha.';
    if (value.length < AuthSettings.minimumPasswordLength) {
      return 'Use ao menos ${AuthSettings.minimumPasswordLength} caracteres.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Criar conta')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Cadastro',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 24),
                    AppTextField(
                      label: 'Nome',
                      controller: _nameController,
                      prefixIcon: Icons.person_outline,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Informe seu nome.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    AppTextField(
                      label: 'E-mail',
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      prefixIcon: Icons.email_outlined,
                      validator: _validateEmail,
                    ),
                    const SizedBox(height: 16),
                    AppTextField(
                      label: 'Senha',
                      controller: _passwordController,
                      obscureText: true,
                      prefixIcon: Icons.lock_outline,
                      validator: _validatePassword,
                    ),
                    const SizedBox(height: 16),
                    AppTextField(
                      label: 'Confirmar senha',
                      controller: _confirmPasswordController,
                      obscureText: true,
                      prefixIcon: Icons.lock_outline,
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Confirme sua senha.';
                        }
                        if (value != _passwordController.text) {
                          return 'As senhas não coincidem.';
                        }
                        return null;
                      },
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 24),
                    AppPrimaryButton(
                      label: _isSubmitting ? 'Criando conta...' : 'Cadastrar',
                      onPressed: _isSubmitting ? null : _submit,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Sua conta começará com '
                      '${AuthSettings.initialSimulatedCredits} créditos '
                      'fictícios, sem valor monetário. O cadastro cria uma '
                      'conta de usuário; não é possível selecionar o papel '
                      'de administrador. A sessão de cadastro não é lembrada '
                      'ao reabrir o aplicativo; marque "Lembrar acesso" no '
                      'próximo login para restaurá-la.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'A autenticação local é acadêmica e não equivale à '
                      'segurança de um backend.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
