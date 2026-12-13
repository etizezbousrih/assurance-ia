from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.urls import include, path

urlpatterns = [
    path('admin/', admin.site.urls),

    path('api/auth/', include('accounts.urls')),
    path('api/vehicles/', include('vehicles.urls')),

    path('api/contracts/', include('contracts.urls')),

    path('api/claims/', include('claims.urls')),
    path('api/expert/', include('claims.urls_expert')),
    path('api/admin/', include('claims.urls_admin')),
    path('api/admin/audit-logs/', include('audit.urls')),
    path('api/pricing/', include('pricing.urls')),
    path('api/assistant/', include('assistant.urls'))
]
if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)