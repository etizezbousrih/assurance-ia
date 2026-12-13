import html
import logging
import secrets

from django.conf import settings
from django.contrib.auth.hashers import check_password, make_password
from django.core.mail import EmailMultiAlternatives, send_mail
from django.db.models import Q
from django.shortcuts import get_object_or_404

from rest_framework import generics, permissions, status
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.response import Response
from rest_framework.views import APIView

from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework_simplejwt.views import TokenObtainPairView

from .models import PasswordResetCode, User
from .serializers import (
    ForgotPasswordSerializer,
    LoginSerializer,
    RegisterExpertSerializer,
    RegisterSerializer,
    ResetPasswordSerializer,
    UserSerializer,
)

logger = logging.getLogger(__name__)

ADMIN_LOGIN_EMAIL = 'admin@gmail.com'
ADMIN_RECOVERY_EMAIL = 'smartbankhub@gmail.com'

DEFAULT_BRAND_NAME = 'AI Assurance'
DEFAULT_RESET_BG_IMAGE_URL = (
    'https://images.unsplash.com/photo-1449965408869-eaa3f722e40d'
    '?auto=format&fit=crop&w=1200&q=80'
)


def resolve_password_reset_targets(raw_email: str) -> tuple[str, str]:
    """
    Retourne (account_email, recipient_email) :
    - account_email : l'adresse du compte utilisateur en base (ex. admin@gmail.com)
    - recipient_email : l'adresse qui reçoit le code OTP par mail (ex. smartbankhub@gmail.com)
    """
    cleaned = (raw_email or '').strip().lower()
    if cleaned in (ADMIN_LOGIN_EMAIL, ADMIN_RECOVERY_EMAIL):
        return ADMIN_LOGIN_EMAIL, ADMIN_RECOVERY_EMAIL
    return cleaned, cleaned


def build_password_reset_email_html(
    code: str,
    recipient_name: str = '',
    bg_image_url: str = DEFAULT_RESET_BG_IMAGE_URL,
    brand_name: str = DEFAULT_BRAND_NAME,
) -> str:
    """Construit le template HTML de l'email OTP avec image d'arrière-plan."""
    safe_brand = html.escape(brand_name)
    safe_code = html.escape(code)
    safe_bg = html.escape(bg_image_url)
    clean_name = (recipient_name or '').strip()
    greeting = f"Bonjour {html.escape(clean_name)}," if clean_name else "Bonjour,"

    return f"""<!DOCTYPE html>
<html lang="fr">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Réinitialisation du mot de passe - {safe_brand}</title>
</head>
<body style="margin:0;padding:0;background-color:#0f172a;font-family:Arial,Helvetica,sans-serif;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0" style="background-color:#0f172a;padding:28px 12px;">
    <tr>
      <td align="center">
        <!-- Carte principale avec image d'arrière-plan -->
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" border="0"
               style="max-width:560px;border-radius:16px;overflow:hidden;background-color:#1e293b;background-image:url('{safe_bg}');background-size:cover;background-position:center;background-repeat:no-repeat;">
          <tr>
            <!-- Voile sombre pour assurer une lecture parfaite sur l'image -->
            <td style="background-color:rgba(15, 23, 42, 0.80);padding:34px 26px;color:#ffffff;">
              <div style="font-size:13px;font-weight:700;letter-spacing:1.4px;text-transform:uppercase;color:#38bdf8;margin-bottom:8px;">
                {safe_brand}
              </div>
              <h1 style="margin:0 0 14px 0;font-size:22px;line-height:1.3;color:#ffffff;">
                Réinitialisation de votre mot de passe
              </h1>
              <p style="margin:0 0 20px 0;font-size:15px;line-height:1.6;color:#e2e8f0;">
                {greeting}<br />
                Nous avons reçu une demande de réinitialisation de mot de passe pour votre espace <strong>{safe_brand}</strong>.
                Veuillez saisir le code de vérification ci-dessous :
              </p>

              <!-- Code OTP -->
              <div style="text-align:center;margin:24px 0;">
                <span style="display:inline-block;padding:14px 28px;font-size:28px;font-weight:700;letter-spacing:8px;color:#ffffff;background-color:#2563eb;border-radius:10px;border:1px solid rgba(255,255,255,0.22);">
                  {safe_code}
                </span>
              </div>

              <p style="margin:0 0 12px 0;font-size:14px;line-height:1.5;color:#cbd5e1;">
                Ce code est valable pendant <strong>10 minutes</strong>. Par mesure de sécurité, ne le communiquez à personne.
              </p>
              <p style="margin:0;font-size:13px;line-height:1.5;color:#94a3b8;">
                Si vous n’êtes pas à l’origine de cette demande, ignorez simplement cet email : votre mot de passe actuel reste inchangé.
              </p>

              <hr style="border:none;border-top:1px solid rgba(255,255,255,0.15);margin:24px 0 16px 0;" />
              <div style="font-size:12px;color:#94a3b8;">
                L’équipe <strong>{safe_brand}</strong> — Service Sécurité &amp; Assistance
              </div>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>"""


# =========================================================
# INSCRIPTION ASSURE
# =========================================================

class RegisterView(generics.CreateAPIView):
    """POST /api/auth/register/"""

    serializer_class = RegisterSerializer
    permission_classes = [permissions.AllowAny]


# =========================================================
# INSCRIPTION EXPERT
# =========================================================

class RegisterExpertView(generics.CreateAPIView):
    """POST /api/auth/register-expert/"""

    serializer_class = RegisterExpertSerializer
    permission_classes = [permissions.AllowAny]

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        serializer.save()

        return Response(
            {
                'detail': (
                    "Demande envoyée. Votre compte sera activé après validation "
                    "par l'administrateur."
                )
            },
            status=status.HTTP_201_CREATED,
        )


# =========================================================
# LOGIN
# =========================================================

class LoginView(TokenObtainPairView):
    """POST /api/auth/login/"""

    serializer_class = LoginSerializer


# =========================================================
# LOGOUT
# =========================================================

class LogoutView(APIView):
    """POST /api/auth/logout/"""

    permission_classes = [permissions.AllowAny]

    def post(self, request):
        refresh_token = request.data.get('refresh')
        if refresh_token:
            try:
                RefreshToken(refresh_token).blacklist()
            except TokenError:
                pass
        return Response(status=status.HTTP_205_RESET_CONTENT)


# =========================================================
# PROFIL UTILISATEUR
# GET /api/auth/me/
# PATCH /api/auth/me/
# =========================================================

class MeView(generics.RetrieveUpdateAPIView):

    serializer_class = UserSerializer
    permission_classes = [permissions.IsAuthenticated]
    parser_classes = [MultiPartParser, FormParser, JSONParser]

    def get_object(self):
        return self.request.user


# =========================================================
# MOT DE PASSE OUBLIE
# POST /api/auth/password/forgot/
# =========================================================

class ForgotPasswordView(APIView):

    permission_classes = [permissions.AllowAny]

    def post(self, request):

        serializer = ForgotPasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        raw_email = serializer.validated_data['email'].strip().lower()
        account_email, recipient_email = resolve_password_reset_targets(raw_email)

        user = User.objects.filter(
            email__iexact=account_email,
            is_active=True,
        ).first()

        if user:

            code = f"{secrets.randbelow(1000000):06d}"

            # Un seul code valide à la fois : les anciens sont invalidés.
            PasswordResetCode.objects.filter(
                user=user,
                used=False,
            ).update(used=True)

            # Le code est stocké haché, comme un mot de passe.
            PasswordResetCode.objects.create(
                user=user,
                code_hash=make_password(code),
            )

            if settings.DEBUG:
                logger.info(
                    "Code OTP généré pour le compte %s (envoi vers %s) : %s",
                    user.email,
                    recipient_email,
                    code,
                )

            brand_name = getattr(settings, 'APP_BRAND_NAME', DEFAULT_BRAND_NAME)
            bg_image_url = getattr(
                settings,
                'PASSWORD_RESET_BG_IMAGE_URL',
                DEFAULT_RESET_BG_IMAGE_URL,
            )
            from_email = getattr(
                settings,
                'DEFAULT_FROM_EMAIL',
                f'{brand_name} <no-reply@ai-assurance.local>',
            )
            full_name = f"{user.first_name or ''} {user.last_name or ''}".strip()

            text_body = (
                f"{brand_name} - Réinitialisation de votre mot de passe\n\n"
                f"Bonjour{' ' + full_name if full_name else ''},\n"
                f"Votre code de vérification est : {code}\n"
                "Ce code est valable 10 minutes.\n\n"
                "Si vous n'êtes pas à l'origine de cette demande, ignorez cet email.\n"
                f"— L'équipe {brand_name}"
            )
            html_body = build_password_reset_email_html(
                code=code,
                recipient_name=full_name,
                bg_image_url=bg_image_url,
                brand_name=brand_name,
            )

            try:
                email_message = EmailMultiAlternatives(
                    subject=f"{brand_name} — Code de réinitialisation du mot de passe",
                    body=text_body,
                    from_email=from_email,
                    to=[recipient_email],
                )
                email_message.attach_alternative(html_body, 'text/html')
                email_message.send(fail_silently=False)
            except Exception:
                # L'erreur s'affiche dans le terminal de Django
                # (identifiants Brevo, expéditeur non validé, etc.).
                logger.exception(
                    "Echec d'envoi de l'email de reinitialisation a %s (compte %s)",
                    recipient_email,
                    user.email,
                )

        # Même réponse que le compte existe ou non (sécurité).
        return Response(
            {'detail': 'Si ce compte existe, un code a été envoyé par email.'},
            status=status.HTTP_200_OK,
        )


# =========================================================
# RESET MOT DE PASSE
# POST /api/auth/password/reset/
# =========================================================

class ResetPasswordView(APIView):

    permission_classes = [permissions.AllowAny]

    def post(self, request):

        serializer = ResetPasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        data = serializer.validated_data

        raw_email = data['email'].strip().lower()
        account_email, _ = resolve_password_reset_targets(raw_email)
        code = data['code'].strip()
        new_password = data['new_password']

        error = Response(
            {'detail': 'Code invalide ou expiré.'},
            status=status.HTTP_400_BAD_REQUEST,
        )

        user = User.objects.filter(
            email__iexact=account_email,
            is_active=True,
        ).first()

        entry = None

        if user:
            entry = PasswordResetCode.objects.filter(
                user=user,
                used=False,
            ).order_by('-created_at').first()

        if not entry or entry.is_expired() or entry.attempts >= 5:
            return error

        if not check_password(code, entry.code_hash):
            entry.attempts += 1
            entry.save(update_fields=['attempts'])
            return error

        user.set_password(new_password)
        user.save(update_fields=['password'])

        entry.used = True
        entry.save(update_fields=['used'])

        return Response(
            {'detail': 'Mot de passe réinitialisé avec succès.'},
            status=status.HTTP_200_OK,
        )


# =========================================================
# PERMISSION ADMIN
# =========================================================

class IsAdminRole(permissions.BasePermission):

    def has_permission(self, request, view):

        user = request.user

        return bool(
            user
            and user.is_authenticated
            and user.role == User.Role.ADMIN
        )


# =========================================================
# LISTE EXPERTS EN ATTENTE
# =========================================================

class PendingExpertsView(APIView):

    permission_classes = [
        permissions.IsAuthenticated,
        IsAdminRole,
    ]

    def get(self, request):

        qs = User.objects.filter(
            role=User.Role.EXPERT,
            is_approved=False,
            is_active=True,
        ).order_by('-date_joined')

        results = [
            {
                'id': u.id,
                'email': u.email,
                'first_name': u.first_name,
                'last_name': u.last_name,
                'phone': u.phone,
                'license_number': u.license_number,
                'date_joined': u.date_joined,
            }
            for u in qs
        ]

        return Response(
            {
                'count': len(results),
                'results': results,
            }
        )


# =========================================================
# APPROUVER UN EXPERT
# =========================================================

class ApproveExpertView(APIView):

    permission_classes = [
        permissions.IsAuthenticated,
        IsAdminRole,
    ]

    def post(self, request, pk):

        user = get_object_or_404(
            User,
            pk=pk,
            role=User.Role.EXPERT,
            is_approved=False,
        )

        user.is_approved = True
        user.save(update_fields=['is_approved'])

        brand_name = getattr(settings, 'APP_BRAND_NAME', DEFAULT_BRAND_NAME)

        send_mail(
            f'{brand_name} — Votre compte expert est activé',
            'Bonjour,\n\n'
            'Votre demande d’inscription en tant qu’expert a été approuvée. '
            'Vous pouvez maintenant vous connecter à votre espace.\n\n'
            f'Cordialement,\nL’équipe {brand_name}',
            settings.DEFAULT_FROM_EMAIL,
            [user.email],
            fail_silently=True,
        )

        return Response(
            {'detail': 'Expert approuvé.'}
        )


# =========================================================
# REFUSER UN EXPERT
# =========================================================

class RejectExpertView(APIView):

    permission_classes = [
        permissions.IsAuthenticated,
        IsAdminRole,
    ]

    def post(self, request, pk):

        user = get_object_or_404(
            User,
            pk=pk,
            role=User.Role.EXPERT,
            is_approved=False,
        )

        user.is_active = False
        user.save(update_fields=['is_active'])

        return Response(
            {'detail': 'Demande refusée.'}
        )


# =========================================================
# GESTION DES UTILISATEURS ET ROLES (US-34)
# =========================================================

class AdminUserListView(APIView):
    """GET /api/auth/admin/users/?role=...&q=..."""

    permission_classes = [
        permissions.IsAuthenticated,
        IsAdminRole,
    ]

    def get(self, request):

        qs = User.objects.all().order_by('-date_joined')

        role = (request.query_params.get('role') or '').strip()
        if role:
            qs = qs.filter(role=role)

        q = (request.query_params.get('q') or '').strip()
        if q:
            qs = qs.filter(
                Q(email__icontains=q)
                | Q(first_name__icontains=q)
                | Q(last_name__icontains=q)
                | Q(phone__icontains=q)
            )

        results = [
            {
                'id': u.id,
                'email': u.email,
                'first_name': u.first_name,
                'last_name': u.last_name,
                'phone': u.phone,
                'role': u.role,
                'is_active': u.is_active,
                'is_approved': getattr(u, 'is_approved', True),
                'is_verified': getattr(u, 'is_verified', False),
                'date_joined': u.date_joined,
            }
            for u in qs
        ]

        return Response(
            {
                'count': len(results),
                'results': results,
            }
        )


class AdminUserDetailView(APIView):
    """PATCH /api/auth/admin/users/<pk>/"""

    permission_classes = [
        permissions.IsAuthenticated,
        IsAdminRole,
    ]

    def patch(self, request, pk):

        target = get_object_or_404(User, pk=pk)

        if target.id == request.user.id:
            return Response(
                {
                    'detail': (
                        'Vous ne pouvez pas modifier votre propre rôle '
                        'ou désactiver votre compte.'
                    )
                },
                status=status.HTTP_400_BAD_REQUEST,
            )

        update_fields = []

        if 'role' in request.data:
            new_role = request.data['role']
            valid_roles = [choice[0] for choice in User.Role.choices]
            if new_role not in valid_roles:
                return Response(
                    {'detail': 'Rôle invalide.'},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            target.role = new_role
            update_fields.append('role')
            if new_role == User.Role.EXPERT and hasattr(target, 'is_approved'):
                target.is_approved = True
                update_fields.append('is_approved')

        if 'is_active' in request.data:
            target.is_active = bool(request.data['is_active'])
            update_fields.append('is_active')

        if update_fields:
            target.save(update_fields=update_fields)

        return Response(
            {
                'id': target.id,
                'email': target.email,
                'role': target.role,
                'is_active': target.is_active,
            }
        )