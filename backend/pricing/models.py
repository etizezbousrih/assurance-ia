from django.db import models


class PriceRule(models.Model):
    """Prix de réparation indicatif pour (marque, modèle, pièce, gravité)."""

    class Category(models.TextChoices):
        ECONOMY = 'Économique', 'Économique'
        MIDDLE = 'Moyenne', 'Moyenne'
        PREMIUM = 'Premium', 'Premium'

    class Severity(models.TextChoices):
        LOW = 'Faible', 'Faible'
        MEDIUM = 'Moyenne', 'Moyenne'
        HIGH = 'Élevée', 'Élevée'

    brand = models.CharField(max_length=50)
    model = models.CharField(max_length=50)
    category = models.CharField(max_length=20, choices=Category.choices)
    part = models.CharField(max_length=50)
    severity = models.CharField(max_length=10, choices=Severity.choices)
    price_min = models.PositiveIntegerField()
    price_max = models.PositiveIntegerField()
    image_url = models.CharField(max_length=255, blank=True, null=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['brand', 'model', 'part', 'severity']
        constraints = [
            models.UniqueConstraint(
                fields=['brand', 'model', 'part', 'severity'],
                name='uniq_price_rule',
            ),
        ]

    def __str__(self):
        return f'{self.brand} {self.model} - {self.part} ({self.severity})'