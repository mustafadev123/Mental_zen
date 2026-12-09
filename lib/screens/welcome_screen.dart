import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, this.onContinue});

  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth >= 600 ? 64.0 : 24.0;

            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [AppTheme.periwinkle, AppTheme.mint],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.periwinkle.withValues(
                                alpha: 0.22,
                              ),
                              blurRadius: 32,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.self_improvement_rounded,
                          size: 58,
                          color: AppTheme.background,
                        ),
                      ),
                      const SizedBox(height: 36),
                      Text(
                        'Mental Zen',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineLarge?.copyWith(
                          fontSize: constraints.maxWidth >= 600 ? 48 : 38,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Your private space for mental wellness.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyLarge?.copyWith(
                          fontSize: constraints.maxWidth >= 600 ? 20 : 16,
                        ),
                      ),
                      const SizedBox(height: 40),
                      if (onContinue != null)
                        FilledButton(
                          onPressed: onContinue,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(220, 52),
                          ),
                          child: const Text('Enter Mental Zen'),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
