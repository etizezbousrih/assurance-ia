from django.contrib.auth import get_user_model
from django.core.management.base import BaseCommand

from assistant.services import send_notification_email, sync_expiry_notifications
from contracts.models import Contract


class Command(BaseCommand):
    help = (
        "Crée les alertes d'expiration de contrat (et les envoie par e-mail). "
        "À lancer une fois par jour : python manage.py send_expiry_alerts"
    )

    def add_arguments(self, parser):
        parser.add_argument('--no-email', action='store_true', help="Ne pas envoyer d'e-mail.")

    def handle(self, *args, **options):
        User = get_user_model()
        holder_ids = Contract.objects.values_list('holder', flat=True).distinct()
        total = emails = 0

        for user in User.objects.filter(pk__in=holder_ids):
            for notification in sync_expiry_notifications(user):
                total += 1
                if not options['no_email'] and send_notification_email(notification):
                    emails += 1

        self.stdout.write(self.style.SUCCESS(
            f'{total} alerte(s) créée(s), {emails} e-mail(s) envoyé(s).'
        ))