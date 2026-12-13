from django.core.management.base import BaseCommand

from claims.models import Claim, Damage
from pricing.services import estimate


class Command(BaseCommand):
    help = 'Recalcule les coûts des dommages à partir de la table de tarification'

    def add_arguments(self, parser):
        parser.add_argument('--all', action='store_true',
                            help='Inclut aussi les dossiers déjà validés')

    def handle(self, *args, **options):
        qs = Damage.objects.select_related('claim__vehicle')
        if not options['all']:
            qs = qs.exclude(claim__status__in=[Claim.Status.VALIDATED, Claim.Status.COMPENSATED])
        updated = missing = 0
        for d in qs:
            v = d.claim.vehicle
            ref = estimate(v.brand, v.model, d.part, d.severity)
            if ref['found']:
                Damage.objects.filter(pk=d.pk).update(cost_min=ref['min'], cost_max=ref['max'])
                updated += 1
            else:
                missing += 1
        self.stdout.write(self.style.SUCCESS(
            f'{updated} dommages recalculés depuis le barème, {missing} sans tarif.'))