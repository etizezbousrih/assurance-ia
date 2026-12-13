from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView

from .views import (
    AdminUserDetailView,
    AdminUserListView,
    ApproveExpertView,
    ForgotPasswordView,
    LoginView,
    LogoutView,
    MeView,
    PendingExpertsView,
    RegisterExpertView,
    RegisterView,
    RejectExpertView,
    ResetPasswordView,
)

urlpatterns = [
    # Inscription
    path('register/', RegisterView.as_view(), name='register'),
    path('register-expert/', RegisterExpertView.as_view(), name='register-expert'),

    # Authentification
    path('login/', LoginView.as_view(), name='login'),
    path('refresh/', TokenRefreshView.as_view(), name='token-refresh'),
    path('logout/', LogoutView.as_view(), name='logout'),

    # Profil assuré / expert connecté
    path('me/', MeView.as_view(), name='me'),

    # Réinitialisation mot de passe
    path('password/forgot/', ForgotPasswordView.as_view(), name='password-forgot'),
    path('password/reset/', ResetPasswordView.as_view(), name='password-reset'),

    # Gestion des experts par l'administrateur
    path('experts/pending/', PendingExpertsView.as_view(), name='experts-pending'),
    path('experts/<int:pk>/approve/', ApproveExpertView.as_view(), name='expert-approve'),
    path('experts/<int:pk>/reject/', RejectExpertView.as_view(), name='expert-reject'),

    # Gestion des utilisateurs et rôles par l'administrateur (US-34)
    path('admin/users/', AdminUserListView.as_view(), name='admin-users-list'),
    path('admin/users/<int:pk>/', AdminUserDetailView.as_view(), name='admin-users-detail'),
]