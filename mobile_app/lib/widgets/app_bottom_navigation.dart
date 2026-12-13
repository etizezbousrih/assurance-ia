
import 'package:flutter/material.dart';

class AppBottomNavigation extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const AppBottomNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: currentIndex,
      onDestinationSelected: onTap,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: 'Accueil',
        ),
        NavigationDestination(
          icon: Icon(Icons.directions_car_outlined),
          label: 'Véhicules',
        ),
        NavigationDestination(
          icon: Icon(Icons.shield_outlined),
          label: 'Contrats',
        ),
        NavigationDestination(
          icon: Icon(Icons.car_crash_outlined),
          label: 'Sinistres',
        ),
      ],
    );
  }
}
