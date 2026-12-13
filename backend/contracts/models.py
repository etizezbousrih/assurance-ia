
from django.conf import settings
from django.db import models
from django.utils import timezone


class Contract(models.Model):

    class Formula(models.TextChoices):
        THIRD_PARTY = 'tiers', 'Responsabilité civile (tiers)'
        INTERMEDIATE = 'intermediaire', 'Tiers + vol et incendie'
        COMPREHENSIVE = 'tous_risques', 'Tous risques'

    number = models.CharField(max_length=20, unique=True)

    holder = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='contracts'
    )

    vehicle = models.ForeignKey(
        'vehicles.Vehicle',
        on_delete=models.PROTECT,
        related_name='contracts'
    )

    formula = models.CharField(
        max_length=20,
        choices=Formula.choices,
        default=Formula.COMPREHENSIVE
    )

    guarantees = models.TextField(blank=True)

    premium = models.DecimalField(
        max_digits=10,
        decimal_places=2
    )

    start_date = models.DateField()
    end_date = models.DateField()

    created_at = models.DateTimeField(auto_now_add=True)

    @property
    def is_active(self):
        today = timezone.localdate()
        return self.start_date <= today <= self.end_date

    @property
    def status(self):
        today = timezone.localdate()

        if today < self.start_date:
            return 'pending'

        if today > self.end_date:
            return 'expired'

        return 'active'

    def __str__(self):
        return self.number
