import 'package:flutter/material.dart';

import 'biometric_service.dart';

/// Verrouille l'application quand elle est restée en arrière-plan trop
/// longtemps (60 s par défaut), si la connexion rapide est activée.
/// L'assuré doit alors confirmer son identité pour revoir ses données.
class AppLockGate extends StatefulWidget {
  final Widget child;

  /// Appelé quand l'assuré préfère se reconnecter avec son mot de passe.
  final Future<void> Function() onUseLogin;
  final Duration lockAfter;

  const AppLockGate({
    super.key,
    required this.child,
    required this.onUseLogin,
    this.lockAfter = const Duration(seconds: 60),
  });

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  DateTime? _backgroundAt;
  bool _locked = false;
  bool _authenticating = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // La fenêtre biométrique provoque elle aussi des changements d'état
    if (_authenticating) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _backgroundAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _backgroundAt;
      _backgroundAt = null;
      if (since != null &&
          DateTime.now().difference(since) >= widget.lockAfter) {
        _lockIfEnabled();
      }
    }
  }

  Future<void> _lockIfEnabled() async {
    if (_locked) return;
    final enabled = await BiometricService.isEnabled();
    if (!enabled || !await BiometricService.isAvailable() || !mounted) return;
    setState(() {
      _locked = true;
      _message = null;
    });
    await _unlock();
  }

  Future<void> _unlock() async {
    if (_authenticating) return;
    _authenticating = true;
    final ok = await BiometricService.authenticate(
      'Déverrouillez l’application pour accéder à votre espace',
    );
    _authenticating = false;
    if (!mounted) return;
    setState(() {
      if (ok) {
        _locked = false;
        _message = null;
      } else {
        _message =
            'Déverrouillage refusé. Réessayez ou utilisez votre mot de passe.';
      }
    });
  }

  Future<void> _useLogin() async {
    setState(() => _locked = false);
    await widget.onUseLogin();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: PopScope(
              canPop: false,
              child: Material(
                color: const Color(0xFF0F2D52),
                child: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.lock_outline,
                            size: 64,
                            color: Colors.white,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Application verrouillée',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Vos données de sinistre et vos documents sont protégés.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70),
                          ),
                          if (_message != null) ...[
                            const SizedBox(height: 14),
                            Text(
                              _message!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.amber),
                            ),
                          ],
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF0F2D52),
                              minimumSize: const Size(240, 50),
                            ),
                            onPressed: _unlock,
                            icon: const Icon(Icons.fingerprint),
                            label: const Text('Déverrouiller'),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            onPressed: _useLogin,
                            child: const Text('Utiliser mon mot de passe'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}