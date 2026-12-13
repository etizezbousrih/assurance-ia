import re
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError

from pricing.models import PriceRule

ROW = re.compile(
    r"\(\s*'([^']*)'\s*,\s*'([^']*)'\s*,\s*'([^']*)'\s*,\s*'([^']*)'\s*,\s*'([^']*)'\s*,"
    r"\s*(\d+)\s*,\s*(\d+)\s*,\s*NOW\(\)\s*,\s*NOW\(\)\s*\)")


class Command(BaseCommand):
    help = 'Importe la table des prix de réparation depuis le fichier SQL'

    def add_arguments(self, parser):
        parser.add_argument('--file', help='Chemin du fichier SQL')

    def handle(self, *args, **options):
        path = (Path(options['file']) if options['file']
                else Path(settings.BASE_DIR) / 'pricing' / 'data' / 'seed_prix_reparations.sql')
        if not path.exists():
            raise CommandError(f'Fichier introuvable : {path}')
        rows = ROW.findall(path.read_text(encoding='utf-8'))
        if not rows:
            raise CommandError('Aucune ligne de prix trouvée dans le fichier.')

        created = updated = 0
        for brand, model, category, part, severity, lo, hi in rows:
            _, was_created = PriceRule.objects.update_or_create(
                brand=brand, model=model, part=part, severity=severity,
                defaults=dict(category=category, price_min=int(lo), price_max=int(hi)))
            created += was_created
            updated += not was_created
        self.stdout.write(self.style.SUCCESS(
            f'{len(rows)} lignes lues : {created} créées, {updated} mises à jour.'))