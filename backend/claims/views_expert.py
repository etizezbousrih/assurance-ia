from django.db.models import Q
from django.utils import timezone
from rest_framework import mixins, status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsExpert
from pricing.services import estimate

from .models import Appointment, Claim, Damage
from .serializers import (ClaimDecisionSerializer, ClaimDetailSerializer,
                          ClaimListSerializer, DamageSerializer)

LOCKED = (Claim.Status.VALIDATED, Claim.Status.COMPENSATED)


def ensure_editable(claim):
    if claim.status in LOCKED:
        raise ValidationError('Ce dossier est déjà validé : il ne peut plus être modifié.')


class ExpertDashboardView(APIView):
    """GET /api/expert/dashboard/ : compteurs et prochains rendez-vous."""
    permission_classes = [IsExpert]

    def get(self, request):
        mine = Claim.objects.filter(expert=request.user)
        upcoming = (Appointment.objects
                    .filter(expert=request.user, scheduled_at__gte=timezone.now(),
                            status__in=['propose', 'confirme'])
                    .select_related('claim', 'claim__insured')
                    .order_by('scheduled_at')[:5])
        return Response({
            'total': mine.count(),
            'pending': mine.filter(status=Claim.Status.PENDING).count(),
            'in_expertise': mine.filter(status=Claim.Status.IN_EXPERTISE).count(),
            'validated': mine.filter(status__in=LOCKED).count(),
            'upcoming_appointments': [{
                'id': a.id, 'claim_id': a.claim_id, 'claim_number': a.claim.number,
                'insured_name': a.claim.insured.get_full_name() or a.claim.insured.email,
                'scheduled_at': a.scheduled_at, 'location': a.location,
                'status': a.status, 'status_label': a.get_status_display(),
            } for a in upcoming],
        })


class ExpertClaimViewSet(viewsets.ReadOnlyModelViewSet):
    """Dossiers affectés à l'expert connecté."""
    permission_classes = [IsExpert]

    def get_queryset(self):
        qs = (Claim.objects.filter(expert=self.request.user)
              .select_related('insured', 'vehicle', 'contract')
              .prefetch_related('damages', 'photos', 'appointments'))
        status_param = self.request.query_params.get('status')
        if status_param:
            qs = qs.filter(status=status_param)
        q = self.request.query_params.get('q', '').strip()
        if q:
            qs = qs.filter(Q(number__icontains=q) | Q(insured__last_name__icontains=q)
                           | Q(vehicle__plate_number__icontains=q))
        return qs

    def get_serializer_class(self):
        return ClaimDetailSerializer if self.action == 'retrieve' else ClaimListSerializer

    def _detail(self, claim, request):
        claim = self.get_queryset().get(pk=claim.pk)      # recharge avec les relations
        return ClaimDetailSerializer(claim, context={'request': request}).data

    @action(detail=True, methods=['post'])
    def start(self, request, pk=None):
        """Passe le dossier de « En attente d'expertise » à « Expertise »."""
        claim = self.get_object()
        if claim.status != Claim.Status.PENDING:
            raise ValidationError("Ce dossier n'est pas en attente d'expertise.")
        claim.status = Claim.Status.IN_EXPERTISE
        claim.save()
        return Response(self._detail(claim, request))

    @action(detail=True, methods=['post'], url_path='damages')
    def add_damage(self, request, pk=None):
        """Ajoute un dommage oublié par l'IA (coût pris du barème s'il n'est pas fourni)."""
        claim = self.get_object()
        ensure_editable(claim)
        serializer = DamageSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        damage = serializer.save(claim=claim, source=Damage.Source.EXPERT,
                                 status=Damage.Status.CONFIRMED, modified_by_expert=True,
                                 confidence=1.0)
        if not damage.cost_min and not damage.cost_max:
            ref = estimate(claim.vehicle.brand, claim.vehicle.model, damage.part, damage.severity)
            if ref['found']:
                damage.cost_min, damage.cost_max = ref['min'], ref['max']
                damage.save()
        return Response(DamageSerializer(damage).data, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=['patch'])
    def notes(self, request, pk=None):
        """Enregistre les observations et le montant retenu (sans valider)."""
        claim = self.get_object()
        ensure_editable(claim)
        serializer = ClaimDecisionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        for field, value in serializer.validated_data.items():
            setattr(claim, field, value)
        claim.save()
        return Response(self._detail(claim, request))

    @action(detail=True, methods=['post'], url_path='validate')
    def validate_claim(self, request, pk=None):
        """Valide le dossier : tous les dommages traités et un montant final saisi."""
        claim = self.get_object()
        if claim.status != Claim.Status.IN_EXPERTISE:
            raise ValidationError("Démarrez d'abord l'expertise de ce dossier.")
        serializer = ClaimDecisionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        for field, value in serializer.validated_data.items():
            setattr(claim, field, value)
        if claim.damages.filter(status=Damage.Status.PENDING).exists():
            raise ValidationError('Validez ou rejetez tous les dommages avant de valider le dossier.')
        if claim.final_amount is None:
            raise ValidationError('Le montant final retenu est obligatoire.')
        claim.status = Claim.Status.VALIDATED
        claim.processed_at = timezone.now()
        claim.save()
        return Response(self._detail(claim, request))


class ExpertDamageViewSet(mixins.UpdateModelMixin, mixins.DestroyModelMixin,
                          viewsets.GenericViewSet):
    """Valider, corriger, rejeter ou supprimer un dommage."""
    permission_classes = [IsExpert]
    serializer_class = DamageSerializer
    http_method_names = ['patch', 'delete']

    def get_queryset(self):
        return Damage.objects.filter(claim__expert=self.request.user).select_related(
            'claim__vehicle')

    def perform_update(self, serializer):
        damage = serializer.instance
        ensure_editable(damage.claim)
        data = serializer.validated_data
        fields = ('part', 'damage_type', 'severity', 'cost_min', 'cost_max')
        changed = any(f in data and data[f] != getattr(damage, f) for f in fields)
        rejected = data.get('status') == Damage.Status.REJECTED
        extra = {}
        # Pièce ou gravité modifiée sans coût fourni : on reprend le tarif du barème
        if (changed and ('part' in data or 'severity' in data)
                and 'cost_min' not in data and 'cost_max' not in data):
            v = damage.claim.vehicle
            ref = estimate(v.brand, v.model, data.get('part', damage.part),
                           data.get('severity', damage.severity))
            if ref['found']:
                extra = {'cost_min': ref['min'], 'cost_max': ref['max']}
        serializer.save(modified_by_expert=damage.modified_by_expert or changed or
                        (rejected and damage.source == Damage.Source.AI), **extra)

    def destroy(self, request, *args, **kwargs):
        damage = self.get_object()
        ensure_editable(damage.claim)
        if damage.source == Damage.Source.AI:
            # Une détection de l'IA est rejetée, pas effacée : elle compte dans le taux de correction
            damage.status = Damage.Status.REJECTED
            damage.modified_by_expert = True
            damage.save()
            return Response(DamageSerializer(damage).data)
        damage.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)