import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/app_widgets.dart';
import '../widgets/dashboard_header.dart';
import '../widgets/quick_actions.dart';

/// Nouvel écran d'accueil : image de voiture, résumé du contrat,
/// actions rapides, véhicule et contrat de l'assuré.
/// Toutes les données sont fournies déjà formatées par l'écran parent.
class DashboardScreen extends StatelessWidget {
  final String userName;
  final bool loading;

  final bool hasVehicle;
  final String vehicleTitle;
  final String plate;
  final String year;

  final bool hasContract;
  final String contractNumber;
  final String formula;
  final String contractState;
  final String validity;
  final String premium;

  final String? claimId;
  final String? claimStatus;

  final Future<void> Function() onRefresh;
  final VoidCallback onDeclareClaim;
  final VoidCallback onOpenVehicles;
  final VoidCallback onOpenProfile;
  final VoidCallback? onOpenContracts;
  final VoidCallback? onLogout;

  const DashboardScreen({
    super.key,
    required this.userName,
    required this.loading,
    required this.hasVehicle,
    required this.vehicleTitle,
    required this.plate,
    required this.year,
    required this.hasContract,
    required this.contractNumber,
    required this.formula,
    required this.contractState,
    required this.validity,
    required this.premium,
    required this.claimId,
    required this.claimStatus,
    required this.onRefresh,
    required this.onDeclareClaim,
    required this.onOpenVehicles,
    required this.onOpenProfile,
    this.onOpenContracts,
    this.onLogout,
  });

  static const double _overlap = 46;

  String get _greeting {
    final hour = DateTime.now().hour;
    return (hour >= 18 || hour < 5) ? 'Bonsoir' : 'Bonjour';
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;

    return RefreshIndicator(
      edgeOffset: topPad + 40,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              DashboardHeader(
                greeting: _greeting,
                userName: userName,
                onRefresh: onRefresh,
                onLogout: onLogout,
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: -_overlap,
                child: _buildContractSummary(),
              ),
            ],
          ),
          const SizedBox(height: _overlap + 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _title('Actions rapides'),
                QuickActions(
                  items: [
                    QuickActionItem(
                      icon: Icons.car_crash_outlined,
                      title: 'Déclarer un sinistre',
                      subtitle: 'Photos et analyse IA',
                      colors: const [Color(0xFFFF8A4C), AppColors.danger],
                      onTap: onDeclareClaim,
                    ),
                    QuickActionItem(
                      icon: Icons.description_outlined,
                      title: 'Mes contrats',
                      subtitle: 'Garanties et validité',
                      colors: const [AppColors.cyan, AppColors.blue],
                      onTap: onOpenContracts ?? onOpenVehicles,
                    ),
                    QuickActionItem(
                      icon: Icons.directions_car_outlined,
                      title: 'Mes véhicules',
                      subtitle: 'Gérer ma flotte',
                      colors: const [AppColors.blue, AppColors.navyLight],
                      onTap: onOpenVehicles,
                    ),
                    QuickActionItem(
                      icon: Icons.person_outline,
                      title: 'Mon profil',
                      subtitle: 'Infos et documents',
                      colors: const [Color(0xFF8B5CF6), Color(0xFF5B21B6)],
                      onTap: onOpenProfile,
                    ),
                  ],
                ),
                if (claimId != null || claimStatus != null) ...[
                  const SizedBox(height: 14),
                  _buildActiveClaim(),
                ],
                if (loading && !hasVehicle && !hasContract)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  _title('Mon véhicule'),
                  _buildVehicle(),
                  _title('Mon contrat'),
                  _buildContract(),
                ],
                _title('Comment ça marche ?'),
                _buildSteps(),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _title(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 12, left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: AppColors.text,
        ),
      ),
    );
  }

  Widget _buildContractSummary() {
    final cleanFormula = formula.trim() == '—' ? '' : formula.trim();
    final title = !hasContract
        ? 'Aucun contrat'
        : (cleanFormula.isEmpty ? 'Mon contrat' : 'Contrat $cleanFormula');
    final subtitle = !hasContract
        ? 'Vos garanties apparaîtront ici'
        : (contractNumber.isEmpty ? validity : 'N° $contractNumber');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.navy, AppColors.blue],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          if (hasContract) ...[
            const SizedBox(width: 8),
            StatusChip.forState(contractState),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveClaim() {
    final id = claimId == null ? '' : ' n° $claimId';
    final status = (claimStatus == null || claimStatus!.trim().isEmpty)
        ? 'En cours'
        : claimStatus!;

    return Card(
      color: const Color(0xFFFFF7ED),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onDeclareClaim,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(
                Icons.pending_actions_outlined,
                color: AppColors.warning,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Dossier$id en cours',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Statut : $status',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVehicle() {
    if (!hasVehicle) {
      return _emptyCard(
        icon: Icons.directions_car_outlined,
        message: 'Aucun véhicule enregistré.',
        actionLabel: 'Ajouter un véhicule',
        onAction: onOpenVehicles,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.directions_car_filled_outlined,
                color: AppColors.blue,
                size: 30,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vehicleTitle.isEmpty ? 'Véhicule' : vehicleTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (plate.isNotEmpty)
                        _pill(Icons.confirmation_number_outlined, plate),
                      if (year.isNotEmpty)
                        _pill(Icons.calendar_today_outlined, year),
                    ],
                  ),
                ],
              ),
            ),
            TextButton(onPressed: onOpenVehicles, child: const Text('Gérer')),
          ],
        ),
      ),
    );
  }

  Widget _buildContract() {
    if (!hasContract) {
      return _emptyCard(
        icon: Icons.description_outlined,
        message: 'Aucun contrat enregistré.',
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              icon: Icons.description_outlined,
              title: 'Détails du contrat',
              trailing: StatusChip.forState(contractState),
            ),
            const SizedBox(height: 10),
            _row('Numéro', contractNumber),
            const Divider(height: 1, color: AppColors.border),
            _row('Formule', formula),
            const Divider(height: 1, color: AppColors.border),
            _row('Validité', validity),
            if (premium.isNotEmpty) ...[
              const Divider(height: 1, color: AppColors.border),
              _row('Prime', premium),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSteps() {
    Widget step(IconData icon, String title, String subtitle, int n) {
      return Expanded(
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: AppColors.blue.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: AppColors.blue, size: 26),
                ),
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppColors.navy,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$n',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
                height: 1.25,
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            step(Icons.photo_camera_outlined, 'Photographiez',
                'les dégâts sous tous les angles', 1),
            step(Icons.auto_awesome_outlined, 'L’IA analyse',
                'et estime les dommages', 2),
            step(Icons.verified_outlined, 'L’expert valide',
                'et traite votre dossier', 3),
          ],
        ),
      ),
    );
  }

  Widget _emptyCard({
    required IconData icon,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(icon, color: AppColors.muted, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: AppColors.muted),
              ),
            ),
            if (actionLabel != null && onAction != null)
              TextButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.muted),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 13.5),
            ),
          ),
          Expanded(
            child: Text(
              value.trim().isEmpty ? '—' : value.trim(),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: AppColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}