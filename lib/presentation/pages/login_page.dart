import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../application/auth_provider.dart';
import '../../application/form_validation.dart';
import '../../data/services/totp.dart';
import '../../theme/app_theme.dart';
import '../navigation/main_navigation_page.dart';
import 'dart:math' as math;
import '../widgets/form_style.dart';
import '../widgets/brand_assets.dart';
import '../widgets/app_buttons.dart';

const double _maxContentWidth = AppExtent.e420;
const double _cardRadius = AppSpacing.s28;
const Duration _motion = Duration(milliseconds: 300);
const String codeLengthMessage = 'El código tiene 6 dígitos.';
const String twoFactorTitle = 'Verificación en dos pasos';
const String loginCardTitle = 'Iniciar sesión';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeFormKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _openApp() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainNavigationPage()),
    );
  }

  Future<void> _handleCode() async {
    if (!_codeFormKey.currentState!.validate()) return;
    await ref.read(authProvider.notifier).verifyCode(_codeController.text);
    if (!mounted) return;
    final state = ref.read(authProvider);
    if (state.user != null) {
      _openApp();
    } else {
      _codeController.clear();
    }
  }

  void _cancelCode() {
    _codeController.clear();
    ref.read(authProvider.notifier).cancelTwoFactor();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    await ref
        .read(authProvider.notifier)
        .login(_usernameController.text.trim(), _passwordController.text);

    final state = ref.read(authProvider);
    if (state.user != null && mounted) _openApp();
  }

  InputDecoration _decoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      prefixIconColor: AppColors.cyanDark,
      suffixIcon: suffix,
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    return AppFormTheme(
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: LayoutBuilder(
          builder: (context, constraints) {
            final insets = MediaQuery.paddingOf(context);
            final vertical = math.max(insets.top, insets.bottom) + AppSpacing.s24;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.s24,
                vertical: vertical,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 2 * vertical).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: _maxContentWidth,
                    ),
                    child: _EntranceFade(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.s24,
                          vertical: AppSpacing.s48,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.all(
                            Radius.circular(_cardRadius),
                          ),
                          boxShadow: AppShadows.card,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: SvgPicture.asset(
                                logoAsset,
                                colorFilter: logoTint,
                                width: MediaQuery.of(context).size.width * 0.6,
                                fit: BoxFit.contain,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.s32),
                            Text(
                              authState.twoFactor == null
                                  ? loginCardTitle
                                  : twoFactorTitle,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textSecondaryDark,
                                  ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.s32),
                            authState.twoFactor == null
                                ? _buildForm(context, authState)
                                : _buildCodeForm(context, authState),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
      ),
      ),
    );
  }

  Widget _buildForm(BuildContext context, AuthState authState) {
    final fieldStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: AppColors.textPrimary,
    );

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _usernameController,
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            style: fieldStyle,
            cursorColor: AppColors.cyanDark,
            cursorErrorColor: AppColors.cyanDark,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: _decoration(
              hint: 'Nombre de usuario',
              icon: Icons.person_rounded,
            ),
            validator: (v) => v == null || v.isEmpty ? requiredMessage : null,
          ),
          const SizedBox(height: AppSpacing.s20),
          TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _passwordController,
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            obscureText: _obscurePassword,
            style: fieldStyle,
            cursorColor: AppColors.cyanDark,
            cursorErrorColor: AppColors.cyanDark,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!ref.read(authProvider).isLoading) _handleLogin();
            },
            decoration: _decoration(
              hint: 'Contraseña',
              icon: Icons.lock_rounded,
              suffix: Padding(
                padding: const EdgeInsets.only(right: AppSpacing.s4),
                child: IconButton(
                  tooltip: _obscurePassword
                      ? 'Mostrar contraseña'
                      : 'Ocultar contraseña',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: AppColors.textMuted,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            validator: (v) => v == null || v.isEmpty ? requiredMessage : null,
          ),
          const SizedBox(height: AppSpacing.s32),
          _errorArea(authState),
          _submitButton(
            context,
            authState,
            label: 'Iniciar sesión',
            onPressed: _handleLogin,
          ),
        ],
      ),
    );
  }
  Widget _errorArea(AuthState authState) {
    return AnimatedSize(
      duration: _motion,
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: _motion,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.15),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: authState.error == null
            ? const SizedBox(width: double.infinity)
            : authState.error == inactivityLogoutMessage
            ? Padding(
                key: ValueKey(authState.error),
                padding: const EdgeInsets.only(bottom: AppSpacing.s16),
                child: Center(
                  child: InfoNote(authState.error!, centered: true),
                ),
              )
            : _ErrorText(
                key: ValueKey(authState.error),
                message: authState.error!,
              ),
      ),
    );
  }

  Widget _submitButton(
    BuildContext context,
    AuthState authState, {
    required String label,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton(
      onPressed: authState.isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.cyanDark,
        foregroundColor: AppColors.onDark,
        disabledBackgroundColor: AppColors.cyanDark,
        disabledForegroundColor: AppColors.onDark,
      ),
      child: authState.isLoading
          ? SizedBox(
              height: AppSpacing.s20,
              width: AppSpacing.s20,
              child: CircularProgressIndicator(
                color: AppColors.onDark,
                strokeWidth: AppStroke.medium,
              ),
            )
          : Text(
              label,
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.onDark,
              ),
            ),
    );
  }

  Widget _buildCodeForm(BuildContext context, AuthState authState) {
    final fieldStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
      color: AppColors.textPrimary,
    );
    return Form(
      key: _codeFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Código de Google Authenticator para '
            '${authState.twoFactor!.username}.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.s20),
          TextFormField(
            key: const ValueKey('two_factor_code_field'),
            controller: _codeController,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(totpDigits),
            ],
            onChanged: (_) => ref.read(authProvider.notifier).clearError(),
            onFieldSubmitted: (_) => _handleCode(),
            style: fieldStyle,
            cursorColor: AppColors.cyanDark,
            cursorErrorColor: AppColors.cyanDark,
            textInputAction: TextInputAction.done,
            decoration: _decoration(
              hint: 'Código de verificación',
              icon: Icons.pin_rounded,
            ),
            validator: (v) => v == null || v.isEmpty
                ? requiredMessage
                : v.length != totpDigits
                ? codeLengthMessage
                : null,
          ),
          const SizedBox(height: AppSpacing.s32),
          _errorArea(authState),
          _submitButton(
            context,
            authState,
            label: 'Verificar',
            onPressed: _handleCode,
          ),
          const SizedBox(height: AppButtons.stackGap),
          AppActionButton(
            label: 'Volver',
            kind: AppButtonKind.neutral,
            onPressed: authState.isLoading ? null : _cancelCode,
          ),
        ],
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  final String message;

  const _ErrorText({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s16),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.error,
          ),
        ),
      ),
    );
  }
}

class _EntranceFade extends StatelessWidget {
  final Widget child;

  const _EntranceFade({required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: _motion,
      curve: Curves.easeOut,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * AppSpacing.s16),
          child: child,
        ),
      ),
    );
  }
}
