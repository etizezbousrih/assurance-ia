"""US-22 : alertes avant l'expiration d'un contrat."""
from django.conf import settings
from django.core.mail import send_mail
from django.utils import timezone

from .models import Notification

# L'assuré est prévenu à 30, 15, 7, 3 et 1 jour(s) de l'échéance,
# puis une dernière fois dans les 7 jours qui suivent l'expiration.
EXPIRY_BANDS = (1, 3, 7, 15, 30)
EXPIRED_GRACE_DAYS = 7


def _band(days_left):
    for band in EXPIRY_BANDS:
        if days_left <= band:
            return band
    return None


def _as_date(value):
    return value.date() if hasattr(value, 'date') else value


def _expiry_texts(number, end, days_left):
    label = f'« {number} »' if number else ''
    when = end.strftime('%d/%m/%Y')
    if days_left < 0:
        return (
            'Contrat expiré',
            f'Votre contrat {label} a expiré le {when}. Contactez votre agence '
            f'pour le renouveler et rester couvert.',
        )
    if days_left == 0:
        delay = "aujourd'hui"
    elif days_left == 1:
        delay = 'demain'
    else:
        delay = f'dans {days_left} jours'
    return (
        'Votre contrat arrive à échéance',
        f'Votre contrat {label} expire {delay} (le {when}). '
        f'Pensez à le renouveler auprès de votre agence.',
    )


def sync_expiry_notifications(user, today=None):
    """
    Crée les alertes d'expiration manquantes pour cet utilisateur.
    Peut être appelée à chaque ouverture de l'app : les doublons sont évités
    grâce à `dedupe_key`. Retourne la liste des alertes nouvellement créées.
    """
    from contracts.models import Contract  # import local : app indépendante

    today = today or timezone.localdate()
    created = []

    for contract in Contract.objects.filter(holder=user):
        end = _as_date(getattr(contract, 'end_date', None))
        if not end:
            continue

        days_left = (end - today).days
        if days_left < 0:
            if days_left < -EXPIRED_GRACE_DAYS:
                continue
            band = 'expired'
        else:
            if getattr(contract, 'is_active', True) is False:
                continue
            found = _band(days_left)
            if found is None:
                continue
            band = str(found)

        number = getattr(contract, 'number', '') or ''
        title, message = _expiry_texts(number, end, days_left)
        key = f'expiry:{contract.pk}:{end.isoformat()}:{band}'

        notification, was_created = Notification.objects.get_or_create(
            user=user,
            dedupe_key=key,
            defaults={
                'kind': Notification.Kind.CONTRACT_EXPIRY,
                'title': title,
                'message': message,
                'contract_id': contract.pk,
            },
        )
        if was_created:
            created.append(notification)

    return created


def send_notification_email(notification):
    """Envoie aussi l'alerte par e-mail (SMTP déjà configuré dans settings.py)."""
    email = getattr(notification.user, 'email', '')
    if not email:
        return False
    return bool(
        send_mail(
            subject=notification.title,
            message=notification.message,
            from_email=getattr(settings, 'DEFAULT_FROM_EMAIL', None),
            recipient_list=[email],
            fail_silently=True,
        )
    )