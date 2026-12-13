from django.urls import path

from .views import (
    AdminClaimAssignExpertView,
    AdminClaimListView,
    AssureClaimDetailView,
    AssureClaimListCreateView,
    AssureClaimSubmitExpertView,
    ClaimExpertiseReportPdfView,
    ExpertClaimAppointmentCreateView,
    ExpertClaimSignReportView,
)

urlpatterns = [
    path('', AssureClaimListCreateView.as_view(), name='claim-list-create'),
    path('admin/', AdminClaimListView.as_view(), name='claim-admin-list'),
    path('<int:pk>/', AssureClaimDetailView.as_view(), name='claim-detail'),
    path('<int:pk>/submit-expert/', AssureClaimSubmitExpertView.as_view(), name='claim-submit-expert'),
    path('<int:pk>/assign-expert/', AdminClaimAssignExpertView.as_view(), name='claim-assign-expert'),
    path('<int:pk>/appointments/', ExpertClaimAppointmentCreateView.as_view(), name='claim-appointment-create'),
    path('<int:pk>/sign-report/', ExpertClaimSignReportView.as_view(), name='claim-sign-report'),
    path('<int:pk>/expertise-report/pdf/', ClaimExpertiseReportPdfView.as_view(), name='claim-expertise-report-pdf'),
]