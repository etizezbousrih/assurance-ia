from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views_expert import ExpertClaimViewSet, ExpertDamageViewSet, ExpertDashboardView

router = DefaultRouter()
router.register('claims', ExpertClaimViewSet, basename='expert-claim')
router.register('damages', ExpertDamageViewSet, basename='expert-damage')

urlpatterns = [
    path('dashboard/', ExpertDashboardView.as_view()),
    path('', include(router.urls)),
]