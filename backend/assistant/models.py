from django.conf import settings
from django.db import models


class Notification(models.Model):
    """Alerte affichée dans l'application de l'assuré (cloche + liste)."""

    class Kind(models.TextChoices):
        CONTRACT_EXPIRY = 'contract_expiry', 'Expiration du contrat'
        CLAIM = 'claim', 'Sinistre'
        GENERAL = 'general', 'Information'

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='notifications',
    )
    kind = models.CharField(max_length=20, choices=Kind.choices, default=Kind.GENERAL)
    title = models.CharField(max_length=120)
    message = models.TextField()
    contract_id = models.PositiveIntegerField(null=True, blank=True)
    claim_id = models.PositiveIntegerField(null=True, blank=True)
    # Évite d'envoyer deux fois la même alerte (ex. « 7 jours avant » du même contrat).
    dedupe_key = models.CharField(max_length=120, blank=True, default='')
    created_at = models.DateTimeField(auto_now_add=True)
    read_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ['-created_at', '-id']
        constraints = [
            models.UniqueConstraint(
                fields=['user', 'dedupe_key'],
                condition=~models.Q(dedupe_key=''),
                name='uniq_notification_dedupe',
            ),
        ]

    def __str__(self):
        return f'{self.user_id} · {self.title}'