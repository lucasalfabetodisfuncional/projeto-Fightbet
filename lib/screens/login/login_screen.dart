import 'package:material_ui/material_ui.dart';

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
import '../register/register_screen.dart';

/// Valida o acesso local e deixa a pessoa escolher se a sessão será lembrada.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    required this.authService,
    required this.creditService,
    required this.bettingService,
    required this.mmaService,
    required this.rankingService,
    required this.themeService,
    this.fightResultService,
    this.initialErrorMessage,
    super.key,
  });

  final AuthService authService;
  final CreditService creditService;
  final BettingService bettingService;
  final MmaService mmaService;
  final RankingService rankingService;
  final ThemeService themeService;
  final FightResultService? fightResultService;
  final String? initialErrorMessage;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _rememberAccess = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _errorMessage = widget.initialErrorMessage;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final user = await widget.authService.login(
        email: _emailController.text,
        password: _passwordController.text,
        rememberAccess: _rememberAccess,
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

  void _openRegistration() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterScreen(
          authService: widget.authService,
          creditService: widget.creditService,
          bettingService: widget.bettingService,
          mmaService: widget.mmaService,
          rankingService: widget.rankingService,
          fightResultService: widget.fightResultService,
          themeService: widget.themeService,
        ),
      ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Entrar')),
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
                      'Acesse sua conta',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 24),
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
                      obscureText: _obscurePassword,
                      prefixIcon: Icons.lock_outline,
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        tooltip: _obscurePassword
                            ? 'Mostrar senha'
                            : 'Ocultar senha',
                      ),
                      validator: (value) => value == null || value.isEmpty
                          ? 'Informe sua senha.'
                          : null,
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _rememberAccess,
                      onChanged: _isSubmitting
                          ? null
                          : (value) => setState(
                              () => _rememberAccess = value ?? false,
                            ),
                      title: const Text('Lembrar acesso'),
                      subtitle: const Text(
                        'Mantém sua sessão neste dispositivo ao reabrir o app.',
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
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
                      label: _isSubmitting ? 'Entrando...' : 'Entrar',
                      onPressed: _isSubmitting ? null : _submit,
                    ),
                    TextButton(
                      onPressed: _isSubmitting ? null : _openRegistration,
                      child: const Text('Criar uma conta'),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Créditos são fictícios e não têm valor monetário. '
                      'A autenticação local não equivale à segurança de um '
                      'backend.',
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
