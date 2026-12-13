from datetime import timedelta

from django.contrib.auth.models import AbstractUser, BaseUserManager
from django.db import models
from django.utils import timezone


class UserManager(BaseUserManager):
    """Explique à Django comment créer un utilisateur avec l'email comme identifiant."""
    use_in_migrations = True

    def create_user(self, email, password=None, **extra):
        if not email:
            raise ValueError("L'email est obligatoire")
        email = self.normalize_email(email)
        user = self.model(email=email, **extra)
        user.set_password(password)  # le mot de passe est hashé, jamais stocké en clair
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password=None, **extra):
        extra.setdefault('is_staff', True)
        extra.setdefault('is_superuser', True)
        extra.setdefault('role', 'admin')
        return self.create_user(email, password, **extra)


class User(AbstractUser):
    class Role(models.TextChoices):
        ASSURE = 'assure', 'Assuré'
        EXPERT = 'expert', 'Expert'
        ADMIN = 'admin', 'Administrateur'

    username = None                       # pas de username, on utilise l'email
    email = models.EmailField(unique=True)
    phone = models.CharField(max_length=20, blank=True)
    role = models.CharField(max_length=10, choices=Role.choices, default=Role.ASSURE)
    photo = models.ImageField(upload_to='profiles/', blank=True, null=True)
    cin_front = models.ImageField(upload_to='cin/', blank=True, null=True)  # recto
    cin_back = models.ImageField(upload_to='cin/', blank=True, null=True)   # verso
    permis_image = models.ImageField(upload_to='permis/', blank=True, null=True)
    is_verified = models.BooleanField(default=False)  # identité vérifiée (US-04)
    is_approved = models.BooleanField(default=True)   # compte expert validé par l'admin
    license_number = models.CharField(max_length=30, blank=True)  # numéro d'agrément (expert)

    USERNAME_FIELD = 'email'              # connexion avec l'email
    REQUIRED_FIELDS = []

    objects = UserManager()

    def __str__(self):
        return self.email


class PasswordResetCode(models.Model):
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name='reset_codes')
    code_hash = models.CharField(max_length=128)   # code haché, comme un mot de passe
    created_at = models.DateTimeField(auto_now_add=True)
    attempts = models.PositiveSmallIntegerField(default=0)
    used = models.BooleanField(default=False)

    def is_expired(self):
        return timezone.now() > self.created_at + timedelta(minutes=10)