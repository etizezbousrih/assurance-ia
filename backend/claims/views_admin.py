from datetime import timedelta
import json

from django.db.models import Avg, Count, DurationField, ExpressionWrapper, F, Q
from django.db.models.functions import TruncMonth
from django.utils import timezone
from rest_framework import viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from accounts.permissions import IsAdminRole
from contracts.models import Contract
from vehicles.models import Vehicle

from .models import Claim, Damage
from .serializers_admin import (
    AdminClaimDetailSerializer,
    AdminClaimListSerializer,
    AdminContractSerializer,
    AdminUserSerializer,
    AdminVehicleSerializer,
    person_name,
)

DONE = [Claim.Status.VALIDATED, Claim.Status.COMPENSATED]


class AdminDashboardView(APIView):
    """GET /api/admin/dashboard/ : statistiques et reporting (section 6.4)."""
    permission_classes = [IsAdminRole]

    def get(self, request):
        claims = Claim.objects.all()
        today = timezone.localdate()

        delays = (
            claims.filter(processed_at__isnull=False)
            .annotate(
                delay=ExpressionWrapper(
                    F('processed_at') - F('created_at'),
                    output_field=DurationField(),
                )
            )
            .aggregate(avg=Avg('delay'))['avg']
        )
        avg_days = round(delays.total_seconds() / 86400, 1) if delays else None

        ai = Damage.objects.filter(source=Damage.Source.AI)
        ai_total = ai.count()
        ai_corrected = ai.filter(modified_by_expert=True).count()

        monthly = (
            claims.filter(created_at__gte=timezone.now() - timedelta(days=180))
            .annotate(month=TruncMonth('created_at'))
            .values('month')
            .annotate(count=Count('id'))
            .order_by('month')
        )

        return Response({
            'claims_total': claims.count(),
            'claims_processed': claims.filter(status__in=DONE).count(),
            'claims_unassigned': claims.filter(expert__isnull=True).count(),
            'avg_processing_days': avg_days,
            'ai_damages_detected': ai_total,
            'ai_damages_corrected': ai_corrected,
            'ai_correction_rate': round(100 * ai_corrected / ai_total, 1) if ai_total else 0,
            'claims_by_status': [
                {'status': code, 'label': label, 'count': claims.filter(status=code).count()}
                for code, label in Claim.Status.choices
            ],
            'claims_by_month': [
                {'month': m['month'].strftime('%Y-%m'), 'count': m['count']}
                for m in monthly
            ],
            'pending_experts': User.objects.filter(
                role='expert', is_approved=False, is_active=True
            ).count(),
            'contracts_expiring_30d': Contract.objects.filter(
                end_date__gte=today, end_date__lte=today + timedelta(days=30)
            ).count(),
            'users': {
                'assures': User.objects.filter(role='assure').count(),
                'experts': User.objects.filter(role='expert', is_approved=True).count(),
                'admins': User.objects.filter(role='admin').count(),
            },
        })


class AdminExpertsView(APIView):
    """GET /api/admin/experts/ : experts approuvés et leur charge de travail."""
    permission_classes = [IsAdminRole]

    def get(self, request):
        experts = (
            User.objects.filter(role='expert', is_approved=True, is_active=True)
            .annotate(
                total=Count('assigned_claims'),
                pending=Count(
                    'assigned_claims',
                    filter=Q(assigned_claims__status=Claim.Status.PENDING),
                ),
                in_expertise=Count(
                    'assigned_claims',
                    filter=Q(assigned_claims__status=Claim.Status.IN_EXPERTISE),
                ),
                validated=Count(
                    'assigned_claims',
                    filter=Q(assigned_claims__status__in=DONE),
                ),
            )
            .order_by('last_name')
        )
        return Response([
            {
                'id': e.id,
                'name': person_name(e),
                'email': e.email,
                'phone': e.phone,
                'license_number': e.license_number,
                'total': e.total,
                'pending': e.pending,
                'in_expertise': e.in_expertise,
                'validated': e.validated,
            }
            for e in experts
        ])


class AdminUserViewSet(viewsets.ModelViewSet):
    """Gestion des utilisateurs (section 6.1) et approbation des experts (6.3)."""
    permission_classes = [IsAdminRole]
    serializer_class = AdminUserSerializer
    http_method_names = ['get', 'post', 'patch', 'head', 'options']

    def get_queryset(self):
        qs = User.objects.all().order_by('-date_joined')
        p = self.request.query_params
        if p.get('role'):
            qs = qs.filter(role=p['role'])
        if p.get('pending') == 'true':
            qs = qs.filter(role='expert', is_approved=False, is_active=True)
        if p.get('is_active') in ('true', 'false'):
            qs = qs.filter(is_active=p['is_active'] == 'true')
        q = p.get('q', '').strip()
        if q:
            qs = qs.filter(
                Q(email__icontains=q)
                | Q(first_name__icontains=q)
                | Q(last_name__icontains=q)
            )
        return qs

    @action(detail=True, methods=['post'])
    def approve(self, request, pk=None):
        user = self.get_object()
        if user.role != 'expert':
            raise ValidationError('Seuls les comptes expert nécessitent une approbation.')
        user.is_approved = True
        user.is_active = True
        user.save()
        return Response(self.get_serializer(user).data)

    @action(detail=True, methods=['post'])
    def reject(self, request, pk=None):
        user = self.get_object()
        if user.role != 'expert':
            raise ValidationError('Seuls les comptes expert nécessitent une approbation.')
        user.is_approved = False
        user.is_active = False
        user.save()
        return Response(self.get_serializer(user).data)


class AdminClaimViewSet(viewsets.ReadOnlyModelViewSet):
    """Tous les sinistres, avec affectation à un expert (section 6.3)."""
    permission_classes = [IsAdminRole]

    def get_queryset(self):
        qs = (
            Claim.objects.select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments')
        )
        p = self.request.query_params
        if p.get('status'):
            qs = qs.filter(status=p['status'])
        if p.get('expert'):
            qs = qs.filter(expert_id=p['expert'])
        if p.get('unassigned') == 'true':
            qs = qs.filter(expert__isnull=True)
        q = p.get('q', '').strip()
        if q:
            qs = qs.filter(
                Q(number__icontains=q)
                | Q(insured__last_name__icontains=q)
                | Q(vehicle__plate_number__icontains=q)
            )
        return qs

    def get_serializer_class(self):
        return AdminClaimDetailSerializer if self.action == 'retrieve' else AdminClaimListSerializer

    @action(detail=True, methods=['post'])
    def assign(self, request, pk=None):
        """POST {"expert": <id>} : affecte le dossier à un expert approuvé."""
        claim = self.get_object()
        if claim.status in DONE:
            raise ValidationError('Dossier déjà validé : affectation impossible.')

        data = request.data
        if isinstance(data, str):
            try:
                data = json.loads(data)
            except json.JSONDecodeError:
                raise ValidationError('Payload JSON invalide.')

        if not isinstance(data, dict):
            raise ValidationError('Format de données invalide.')

        expert_id = data.get('expert')
        if not expert_id:
            raise ValidationError("L'identifiant de l'expert est requis.")

        expert = User.objects.filter(
            pk=expert_id, role='expert', is_approved=True, is_active=True
        ).first()
        if not expert:
            raise ValidationError('Expert invalide ou non approuvé.')

        claim.expert = expert
        if claim.status in (Claim.Status.DECLARED, Claim.Status.RECEIVED):
            claim.status = Claim.Status.PENDING
        claim.save()
        return Response(AdminClaimListSerializer(claim, context={'request': request}).data)


class AdminContractViewSet(viewsets.ModelViewSet):
    """Contrats : création, modification, consultation, échéances (section 6.2)."""
    permission_classes = [IsAdminRole]
    serializer_class = AdminContractSerializer
    http_method_names = ['get', 'post', 'patch', 'head', 'options']

    def get_queryset(self):
        qs = Contract.objects.select_related('holder', 'vehicle').order_by('-created_at')
        p = self.request.query_params
        today = timezone.localdate()
        if p.get('expiring') == 'true':
            qs = qs.filter(end_date__gte=today, end_date__lte=today + timedelta(days=30))
        if p.get('active') == 'true':
            qs = qs.filter(start_date__lte=today, end_date__gte=today)
        q = p.get('q', '').strip()
        if q:
            qs = qs.filter(
                Q(number__icontains=q)
                | Q(holder__last_name__icontains=q)
                | Q(vehicle__plate_number__icontains=q)
            )
        return qs


class AdminVehicleViewSet(viewsets.ReadOnlyModelViewSet):
    """Liste des véhicules, utile pour créer un contrat."""
    permission_classes = [IsAdminRole]
    serializer_class = AdminVehicleSerializer

    def get_queryset(self):
        qs = Vehicle.objects.select_related('owner').order_by('-created_at')
        if self.request.query_params.get('owner'):
            qs = qs.filter(owner_id=self.request.query_params['owner'])
        return qs