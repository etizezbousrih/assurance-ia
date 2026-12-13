from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import AIDetectEstimateView, EstimateView, PartsView, PriceRuleViewSet

router = DefaultRouter()
router.register('rules', PriceRuleViewSet, basename='price-rule')

urlpatterns = [
    path('estimate/', EstimateView.as_view()),
    path('parts/', PartsView.as_view()),
    path('', include(router.urls)),
    path("ai-estimate/", AIDetectEstimateView.as_view(), name="pricing-ai-estimate"),
]