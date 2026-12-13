from rest_framework.permissions import BasePermission


class IsAssure(BasePermission):
    """Réservé aux assurés (application mobile)."""
    def has_permission(self, request, view):
        return request.user.is_authenticated and request.user.role == 'assure'


class IsExpert(BasePermission):
    """Réservé aux experts approuvés (portail Expert)."""
    def has_permission(self, request, view):
        u = request.user
        return u.is_authenticated and u.role == 'expert' and u.is_approved


class IsAdminRole(BasePermission):
    """Réservé aux administrateurs (portail Admin)."""
    def has_permission(self, request, view):
        return request.user.is_authenticated and request.user.role == 'admin'