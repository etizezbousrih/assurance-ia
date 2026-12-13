from django.db.models import Q
from rest_framework import permissions
from rest_framework.generics import ListAPIView
from .models import AuditLog
from .serializers import AuditLogSerializer


class IsAdminRole(permissions.BasePermission):
    def has_permission(self, request, view):
        return bool(
            request.user
            and request.user.is_authenticated
            and (getattr(request.user, "role", None) == "admin" or request.user.is_staff)
        )


class AuditLogListView(ListAPIView):
    serializer_class = AuditLogSerializer
    permission_classes = [IsAdminRole]

    def get_queryset(self):
        qs = AuditLog.objects.order_by("-created_at", "-id")
        category = (self.request.query_params.get("category") or "").strip()
        level = (self.request.query_params.get("level") or "").strip()
        search = (self.request.query_params.get("search") or "").strip()

        if category and category != "all":
            qs = qs.filter(category=category)
        if level and level != "all":
            qs = qs.filter(level=level)
        if search:
            qs = qs.filter(
                Q(actor_email__icontains=search)
                | Q(action__icontains=search)
                | Q(target_id__icontains=search)
                | Q(description__icontains=search)
            )
        return qs[:200]