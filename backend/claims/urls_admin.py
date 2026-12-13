from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views_admin import (
    AdminClaimViewSet,
    AdminContractViewSet,
    AdminDashboardView,
    AdminExpertsView,
    AdminUserViewSet,
    AdminVehicleViewSet,
)

router = DefaultRouter()
router.register('users', AdminUserViewSet, basename='admin-user')
router.register('claims', AdminClaimViewSet, basename='admin-claim')
router.register('contracts', AdminContractViewSet, basename='admin-contract')
router.register('vehicles', AdminVehicleViewSet, basename='admin-vehicle')

urlpatterns = [
    path('dashboard/', AdminDashboardView.as_view()),
    path('experts/', AdminExpertsView.as_view()),
    path('', include(router.urls)),
]