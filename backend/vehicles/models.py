from django.conf import settings
from django.db import models


class Vehicle(models.Model):
    INSURANCE_COMPANIES = [
        ('STAR', 'STAR Assurances'),
        ('COMAR', 'COMAR Assurances'),
        ('GAT', 'GAT Assurances'),
        ('AMI', 'AMI Assurances'),
        ('MAGHREBIA', 'Assurances Maghrebia'),
        ('LLOYD', 'Lloyd Tunisien'),
        ('CARTE', 'CARTE Assurances'),
        ('ZITOUNA_TAKAFUL', 'Zitouna Takaful'),
        ('ASTREE', 'Astrée Assurances'),
        ('BIAT', 'Assurances BIAT'),
        ('AUTRE', 'Autre'),
    ]

    owner = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='vehicles',
    )
    brand = models.CharField(max_length=50)                       # marque
    model = models.CharField(max_length=50)                       # modèle
    plate_number = models.CharField(max_length=20, unique=True)   # immatriculation
    year = models.PositiveSmallIntegerField()
    vin = models.CharField(max_length=17, blank=True)             # numéro de châssis
    insurance_company = models.CharField(
        max_length=50,
        choices=INSURANCE_COMPANIES,
        blank=True,
        default='',
    )                                                             # compagnie d'assurance
    insurance_agency = models.CharField(
        max_length=100,
        blank=True,
        default='',
    )                                                             # agence / ville (ex. Agence Zarzis)
    registration_card = models.ImageField(
        upload_to='vehicles/cartes_grises/',
        blank=True,
        null=True,
    )                                                             # carte grise
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return f'{self.brand} {self.model} ({self.plate_number})'


class VehiclePhoto(models.Model):
    vehicle = models.ForeignKey(Vehicle, on_delete=models.CASCADE, related_name='photos')
    image = models.ImageField(upload_to='vehicles/photos/')
    uploaded_at = models.DateTimeField(auto_now_add=True)