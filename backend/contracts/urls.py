from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import (
    AdminContractDetailView,
    AdminContractInsuredsView,
    AdminContractListCreateView,
    ContractViewSet,
)

router = DefaultRouter()
router.register(r'', ContractViewSet, basename='contract')

urlpatterns = [
    # Routes Admin Contrats (US-35)
    path('admin/contracts/insureds/', AdminContractInsuredsView.as_view(), name='admin-contract-insureds'),
    path('admin/contracts/', AdminContractListCreateView.as_view(), name='admin-contracts-list-create'),
    path('admin/contracts/<int:pk>/', AdminContractDetailView.as_view(), name='admin-contracts-detail'),

    # Routes Assuré (ViewSet)
    path('', include(router.urls)),
]