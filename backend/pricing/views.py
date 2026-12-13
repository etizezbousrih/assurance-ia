import requests
from django.db.models import Q
from rest_framework import status, viewsets
from rest_framework.exceptions import ValidationError
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsAdminRole

from .estimation import estimer_depuis_detections
from .models import PriceRule
from .serializers import PriceRuleSerializer
from .services import estimate

AI_SERVICE_URL = "http://localhost:8001/detect"


class EstimateView(APIView):
    """GET /api/pricing/estimate/?brand=&model=&part=&severity= : fourchette indicative."""

    def get(self, request):
        p = request.query_params
        values = [p.get(k, '').strip() for k in ('brand', 'model', 'part', 'severity')]
        if not all(values):
            raise ValidationError('brand, model, part et severity sont obligatoires.')
        return Response(estimate(*values))


class PartsView(APIView):
    """GET /api/pricing/parts/ : liste des pièces du barème."""

    def get(self, request):
        parts = PriceRule.objects.order_by('part').values_list('part', flat=True).distinct()
        return Response(list(parts))


class PriceRuleViewSet(viewsets.ModelViewSet):
    """Gestion de la table de tarification (administrateur)."""
    permission_classes = [IsAdminRole]
    serializer_class = PriceRuleSerializer

    def get_queryset(self):
        qs = PriceRule.objects.all()
        p = self.request.query_params
        if p.get('brand'):
            qs = qs.filter(brand__iexact=p['brand'])
        if p.get('model'):
            qs = qs.filter(model__iexact=p['model'])
        q = p.get('q', '').strip()
        if q:
            qs = qs.filter(Q(brand__icontains=q) | Q(model__icontains=q) | Q(part__icontains=q))
        return qs


class AIDetectEstimateView(APIView):
    """
    POST /api/pricing/ai-estimate/ (multipart/form-data)
    Envoie une ou plusieurs photos au service YOLOv8 (port 8001) et calcule l'estimation
    indicative à partir des règles PriceRule (US-12, US-13, US-14, US-38).
    """
    parser_classes = [MultiPartParser, FormParser]
    permission_classes = [AllowAny]

    def post(self, request):
        files = request.FILES.getlist("photos") or (
            [request.FILES["file"]] if "file" in request.FILES else []
        )
        if not files:
            raise ValidationError("Veuillez envoyer au moins une photo ('photos' ou 'file').")

        brand = request.data.get("brand", "").strip()
        model_name = request.data.get("model", "").strip()
        preferred_part = request.data.get("part")
        if preferred_part is not None:
            preferred_part = preferred_part.strip() or None

        photos_result = []
        all_damages = []

        for f in files:
            f.seek(0)
            try:
                resp = requests.post(
                    AI_SERVICE_URL,
                    files={"file": (f.name, f.read(), f.content_type or "image/jpeg")},
                    timeout=30,
                )
                resp.raise_for_status()
                ai_data = resp.json()
            except requests.RequestException as exc:
                return Response(
                    {"detail": "Service d'analyse IA indisponible.", "error": str(exc)},
                    status=status.HTTP_503_SERVICE_UNAVAILABLE,
                )

            damages = ai_data.get("damages", [])
            for dmg in damages:
                all_damages.append({**dmg, "photo": f.name})

            photos_result.append({
                "filename": f.name,
                "image_width": ai_data.get("image_width"),
                "image_height": ai_data.get("image_height"),
                "count": ai_data.get("count", len(damages)),
                "damages": damages,
            })

        estimation = estimer_depuis_detections(
            all_damages,
            brand=brand,
            model_name=model_name,
            preferred_part=preferred_part,
        )

        return Response(
            {
                "photos_count": len(photos_result),
                "total_damages": len(all_damages),
                "photos": photos_result,
                "damages": all_damages,
                "estimation": estimation,
            },
            status=status.HTTP_200_OK,
        )