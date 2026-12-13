from django.urls import path

from .views import (
    ChatView,
    MarkAllReadView,
    MarkReadView,
    NotificationListView,
    UnreadCountView,
)

urlpatterns = [
    path('chat/', ChatView.as_view(), name='assistant-chat'),
    path('notifications/', NotificationListView.as_view(), name='notification-list'),
    path('notifications/unread-count/', UnreadCountView.as_view(), name='notification-unread'),
    path('notifications/read-all/', MarkAllReadView.as_view(), name='notification-read-all'),
    path('notifications/<int:pk>/read/', MarkReadView.as_view(), name='notification-read'),
]