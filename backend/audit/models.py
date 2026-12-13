from django.conf import settings
from django.db import models


class AuditLog(models.Model):
    class Category(models.TextChoices):
        CONTRACT = 'contract', 'Contrats'
        USER = 'user', 'Utilisateurs & Rôles'
        CLAIM = 'claim', 'Sinistres & Expertise'
        AUTH = 'auth', 'Authentification & Sécurité'
        SYSTEM = 'system', 'Système & IA'

    class Level(models.TextChoices):
        INFO = 'info', 'Info'
        SUCCESS = 'success', 'Succès'
        WARNING = 'warning', 'Avertissement'
        ERROR = 'error', 'Erreur'

    actor = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='audit_logs',
    )
    actor_email = models.EmailField(blank=True)
    actor_role = models.CharField(max_length=50, blank=True)
    category = models.CharField(
        max_length=20, choices=Category.choices, default=Category.SYSTEM
    )
    level = models.CharField(
        max_length=15, choices=Level.choices, default=Level.INFO
    )
    action = models.CharField(max_length=120)
    target_type = models.CharField(max_length=80, blank=True)
    target_id = models.CharField(max_length=80, blank=True)
    description = models.TextField(blank=True)
    metadata = models.JSONField(default=dict, blank=True)
    ip_address = models.GenericIPAddressField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']

    def __str__(self):
        return f"[{self.created_at:%Y-%m-%d %H:%M}] {self.action} ({self.actor_email or 'système'})"


def record_audit_log(
    *,
    request=None,
    actor=None,
    category: str = AuditLog.Category.SYSTEM,
    level: str = AuditLog.Level.INFO,
    action: str,
    target_type: str = '',
    target_id: str = '',
    description: str = '',
    metadata: dict | None = None,
):
    user = actor or (request.user if request and getattr(request.user, 'is_authenticated', False) else None)
    ip = None
    if request:
        x_forwarded_for = request.META.get('HTTP_X_FORWARDED_FOR')
        ip = x_forwarded_for.split(',')[0].strip() if x_forwarded_for else request.META.get('REMOTE_ADDR')

    return AuditLog.objects.create(
        actor=user,
        actor_email=getattr(user, 'email', '') or '',
        actor_role=getattr(user, 'role', '') or ('Administrateur' if getattr(user, 'is_superuser', False) else ''),
        category=category,
        level=level,
        action=action,
        target_type=target_type,
        target_id=str(target_id),
        description=description,
        metadata=metadata or {},
        ip_address=ip,
    )