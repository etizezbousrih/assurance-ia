import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// En-tête de l'écran d'accueil : image de voiture de nuit en plein fond,
/// salutation personnalisée et bouton de rafraîchissement.
class DashboardHeader extends StatelessWidget {
  /// Hauteur visible de l'en-tête (hors barre d'état).
  static const double baseHeight = 330;

  final String greeting;
  final String userName;
  final VoidCallback onRefresh;
  final VoidCallback? onLogout;

  const DashboardHeader({
    super.key,
    required this.greeting,
    required this.userName,
    required this.onRefresh,
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: SizedBox(
        height: topPad + baseHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.night),
            Image.asset(
              kCarSceneAsset,
              fit: BoxFit.cover,
              alignment: const Alignment(-0.3, 0),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.night.withValues(alpha: 0.80),
                    AppColors.night.withValues(alpha: 0.10),
                    AppColors.night.withValues(alpha: 0.05),
                    AppColors.night.withValues(alpha: 0.75),
                  ],
                  stops: const [0.0, 0.32, 0.6, 1.0],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, topPad + 8, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: const Icon(
                          Icons.shield_outlined,
                          color: AppColors.cyan,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Assurance Auto IA',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualiser',
                        onPressed: onRefresh,
                        icon: const Icon(Icons.sync, color: Colors.white),
                      ),
                      if (onLogout != null)
                        IconButton(
                          tooltip: 'Se déconnecter',
                          onPressed: onLogout,
                          icon: const Icon(Icons.logout, color: Colors.white),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '$greeting,',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    userName.isEmpty ? 'Cher assuré' : userName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
