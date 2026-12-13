from django.utils import timezone
from rest_framework import permissions, status
from rest_framework.response import Response
from rest_framework.views import APIView

from .chatbot import answer
from .models import Notification
from .services import sync_expiry_notifications


def _serialize(n):
    return {
        'id': n.id,
        'kind': n.kind,
        'title': n.title,
        'message': n.message,
        'claim_id': n.claim_id,
        'contract_id': n.contract_id,
        'created_at': n.created_at.isoformat(),
        'read': n.read_at is not None,
    }


class NotificationListView(APIView):
    """GET /api/assistant/notifications/ : alertes de l'assuré (les plus récentes d'abord)."""

    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        sync_expiry_notifications(request.user)
        qs = Notification.objects.filter(user=request.user)[:50]
        return Response([_serialize(n) for n in qs])


class UnreadCountView(APIView):
    """GET /api/assistant/notifications/unread-count/ : pastille de la cloche."""

    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        sync_expiry_notifications(request.user)
        count = Notification.objects.filter(user=request.user, read_at__isnull=True).count()
        return Response({'count': count})


class MarkReadView(APIView):
    """POST /api/assistant/notifications/<id>/read/"""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request, pk):
        Notification.objects.filter(
            user=request.user, pk=pk, read_at__isnull=True
        ).update(read_at=timezone.now())
        return Response({'ok': True})


class MarkAllReadView(APIView):
    """POST /api/assistant/notifications/read-all/"""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        Notification.objects.filter(
            user=request.user, read_at__isnull=True
        ).update(read_at=timezone.now())
        return Response({'ok': True})


class ChatView(APIView):
    """POST /api/assistant/chat/  {"message": "..."} -> {reply, intent, suggestions}"""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request):
        message = str(request.data.get('message') or '').strip()
        if not message:
            return Response(
                {'detail': 'Écrivez votre question.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if len(message) > 500:
            return Response(
                {'detail': 'Question trop longue (500 caractères maximum).'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        return Response(answer(request.user, message))