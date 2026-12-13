from django.conf import settings
from django.db import models
from django.db.models import Sum   # AJOUT
from django.utils import timezone


class Claim(models.Model):
    class Status(models.TextChoices):
        DECLARED = 'declare', 'Déclaration envoyée'
        RECEIVED = 'recu', 'Dossier reçu'
        PENDING = 'attente_expertise', "En attente d'expertise"
        IN_EXPERTISE = 'expertise', 'Expertise'
        VALIDATED = 'validation', 'Validation'
        COMPENSATED = 'indemnisation', 'Indemnisation'

    number = models.CharField(max_length=20, unique=True, blank=True)
    insured = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
                                related_name='claims')
    vehicle = models.ForeignKey('vehicles.Vehicle', on_delete=models.PROTECT,
                                related_name='claims')
    contract = models.ForeignKey('contracts.Contract', on_delete=models.SET_NULL,
                                 null=True, blank=True, related_name='claims')
    expert = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
                               null=True, blank=True, related_name='assigned_claims',
                               limit_choices_to={'role': 'expert'})
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.DECLARED)
    accident_date = models.DateTimeField()
    collision_type = models.CharField(max_length=50, blank=True)
    description = models.TextField(blank=True)
    vehicles_involved = models.PositiveSmallIntegerField(default=2)
    latitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    longitude = models.DecimalField(max_digits=9, decimal_places=6, null=True, blank=True)
    address = models.CharField(max_length=255, blank=True)
    third_party_name = models.CharField(max_length=100, blank=True)
    third_party_plate = models.CharField(max_length=20, blank=True)
    third_party_insurer = models.CharField(max_length=100, blank=True)
    expert_notes = models.TextField(blank=True)
    final_amount = models.DecimalField(max_digits=10, decimal_places=2, null=True, blank=True)
    signature_image = models.TextField(blank=True, default="")
    expert_signed = models.BooleanField(default=False)
    signed_by = models.CharField(max_length=255, blank=True, default="")
    signed_at = models.DateTimeField(null=True, blank=True)
    processed_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['-created_at']

    def save(self, *args, **kwargs):
        if not self.number:
            year = timezone.now().year
            count = Claim.objects.filter(number__startswith=f'SIN-{year}-').count() + 1
            self.number = f'SIN-{year}-{count:04d}'
        super().save(*args, **kwargs)

    # AJOUT : fourchette totale du dossier (les dommages rejetés ne comptent pas)
    @property
    def estimated_range(self):
        r = self.damages.exclude(status='rejete').aggregate(
            mn=Sum('cost_min'), mx=Sum('cost_max'))
        return r['mn'] or 0, r['mx'] or 0

    def __str__(self):
        return self.number


class ClaimPhoto(models.Model):
    claim = models.ForeignKey(Claim, on_delete=models.CASCADE, related_name='photos')
    image = models.ImageField(upload_to='claims/photos/')
    angle = models.CharField(max_length=30, blank=True)
    uploaded_at = models.DateTimeField(auto_now_add=True)


class Damage(models.Model):
    class DamageType(models.TextChoices):
        SCRATCH = 'rayure', 'Rayure'
        DENT = 'bosse', 'Bosse'
        CRACK = 'fissure', 'Fissure'
        GLASS = 'vitre', 'Vitre brisée'
        LAMP = 'phare', 'Phare cassé'
        TIRE = 'pneu', 'Pneu crevé'

    class Severity(models.TextChoices):
        MINOR = 'legere', 'Légère'
        MODERATE = 'moyenne', 'Moyenne'
        SEVERE = 'grave', 'Grave'

    class Status(models.TextChoices):
        PENDING = 'a_valider', 'À valider'
        CONFIRMED = 'confirme', 'Confirmé'
        REJECTED = 'rejete', 'Rejeté'

    class Source(models.TextChoices):
        AI = 'ia', 'IA'
        EXPERT = 'expert', 'Expert'

    claim = models.ForeignKey(Claim, on_delete=models.CASCADE, related_name='damages')
    part = models.CharField(max_length=60)
    damage_type = models.CharField(max_length=10, choices=DamageType.choices)
    severity = models.CharField(max_length=10, choices=Severity.choices)
    confidence = models.FloatField(default=0)
    cost_min = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    cost_max = models.DecimalField(max_digits=10, decimal_places=2, default=0)
    source = models.CharField(max_length=10, choices=Source.choices, default=Source.AI)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.PENDING)
    modified_by_expert = models.BooleanField(default=False)

    # AJOUT : le prix vient TOUJOURS de la table de tarification
    def save(self, *args, **kwargs):
        from pricing.services import estimate
        v = self.claim.vehicle
        r = estimate(v.brand, v.model, self.part, self.severity)
        if r['found']:
            self.cost_min, self.cost_max = r['min'], r['max']
        else:
            self.cost_min = self.cost_max = 0
        super().save(*args, **kwargs)

    def __str__(self):
        return f'{self.part} - {self.get_damage_type_display()}'


class Appointment(models.Model):
    class Status(models.TextChoices):
        PROPOSED = 'propose', 'Proposé'
        CONFIRMED = 'confirme', 'Confirmé'
        RESCHEDULE = 'report', 'Report demandé'
        DONE = 'termine', 'Terminé'

    claim = models.ForeignKey(Claim, on_delete=models.CASCADE, related_name='appointments')
    expert = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
                               null=True, related_name='appointments')
    scheduled_at = models.DateTimeField()
    location = models.CharField(max_length=255, blank=True)
    status = models.CharField(max_length=10, choices=Status.choices, default=Status.PROPOSED)