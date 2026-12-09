import 'package:material_ui/material_ui.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const firebaseConfigurationExists = bool.fromEnvironment(
      'MENTAL_ZEN_FIREBASE_CONFIGURED',
      defaultValue: false,
    );

    if (!firebaseConfigurationExists) {
      return Scaffold(
        appBar: AppBar(title: const Text('Account required')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off_outlined,
                        size: 48,
                        color: Color(0xFFA5B4FC),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Firebase setup required',
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Mental Zen has not been given a real Firebase project configuration. Private account screens remain protected until an authorized team member runs FlutterFire configuration.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                        label: const Text('Back'),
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

    return child;
  }
}
