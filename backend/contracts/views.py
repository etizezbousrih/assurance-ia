from datetime import datetime

from django.db.models import Count, Q
from django.shortcuts import get_object_or_404
from django.utils.dateparse import parse_date
from rest_framework import permissions, status, viewsets
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.models import User
from accounts.views import IsAdminRole
from audit.models import AuditLog, record_audit_log
from vehicles.models import Vehicle
from .models import Contract
from .serializers import AdminContractSerializer, ContractSerializer


def generate_contract_number():
    year = datetime.now().year
    last_contract = (
        Contract.objects.filter(number__startswith=f'CTR-{year}-')
        .order_by('-id')
        .first()
    )

    if last_contract:
        try:
            last_number = int(last_contract.number.split('-')[-1])
            next_number = last_number + 1
        except (ValueError, IndexError):
            next_number = 1
    else:
        next_number = 1

    return f'CTR-{year}-{next_number:04d}'


def _parse_input_date(value):
    if value is None or value == '':
        return None
    if hasattr(value, 'year'):
        return value
    return parse_date(str(value))


def _has_overlapping_contract(vehicle, start_date, end_date, exclude_pk=None):
    """
    Vérifie si un contrat existant sur le véhicule chevauche [start_date, end_date].
    """
    if not start_date or not end_date:
        return False

    qs = Contract.objects.filter(
        vehicle=vehicle,
        start_date__lte=end_date,
        end_date__gte=start_date,
    )
    if exclude_pk is not None:
        qs = qs.exclude(pk=exclude_pk)
    return qs.exists()


class ContractViewSet(viewsets.ModelViewSet):
    serializer_class = ContractSerializer
    permission_classes = [permissions.IsAuthenticated]

    def get_queryset(self):
        return Contract.objects.filter(holder=self.request.user).select_related(
            'vehicle'
        )

    def perform_create(self, serializer):
        vehicle = serializer.validated_data['vehicle']
        start_date = serializer.validated_data['start_date']
        end_date = serializer.validated_data['end_date']

        if vehicle.owner != self.request.user:
            raise ValidationError("Ce véhicule ne vous appartient pas.")

        if end_date < start_date:
            raise ValidationError(
                "La date d'échéance doit être postérieure ou égale à la date de début."
            )

        if _has_overlapping_contract(vehicle, start_date, end_date):
            raise ValidationError(
                "Ce véhicule possède déjà un contrat couvrant cette période."
            )

        contract = serializer.save(
            holder=self.request.user,
            number=generate_contract_number(),
        )

        record_audit_log(
            request=self.request,
            category=AuditLog.Category.CONTRACT,
            level=AuditLog.Level.SUCCESS,
            action="Création d'un contrat par l'assuré",
            target_type="Contrat",
            target_id=contract.number,
            description=(
                f"Contrat {contract.number} créé pour {self.request.user.email} "
                f"sur le véhicule #{vehicle.id}."
            ),
            metadata={
                "holder_id": self.request.user.id,
                "vehicle_id": vehicle.id,
                "start_date": str(contract.start_date),
                "end_date": str(contract.end_date),
            },
        )


# =========================================================
# GESTION DES CONTRATS PAR L'ADMINISTRATEUR (US-35)
# =========================================================

class AdminContractInsuredsView(APIView):
    """GET /api/admin/contracts/insureds/?q=..."""

    permission_classes = [permissions.IsAuthenticated, IsAdminRole]

    def get(self, request):
        qs = (
            User.objects.filter(role=User.Role.ASSURE)
            .annotate(contracts_count=Count('contracts'))
            .order_by('id')
        )

        q = (request.query_params.get('q') or '').strip()
        if q:
            qs = qs.filter(
                Q(email__icontains=q)
                | Q(first_name__icontains=q)
                | Q(last_name__icontains=q)
                | Q(phone__icontains=q)
            )

        vehicles_by_owner = {}
        for v in Vehicle.objects.filter(owner_id__in=qs.values_list('id', flat=True)).order_by('-id'):
            vehicles_by_owner.setdefault(v.owner_id, []).append(
                {
                    'id': v.id,
                    'plate_number': getattr(v, 'plate_number', ''),
                    'brand': getattr(v, 'brand', ''),
                    'model': getattr(v, 'model', ''),
                    'insurance_company': getattr(v, 'insurance_company_display', None)
                    or getattr(v, 'insurance_company', ''),
                    'insurance_agency': getattr(v, 'insurance_agency', ''),
                }
            )

        results = [
            {
                'id': u.id,
                'email': u.email,
                'first_name': u.first_name,
                'last_name': u.last_name,
                'full_name': f"{u.first_name} {u.last_name}".strip() or u.email,
                'phone': u.phone,
                'contracts_count': u.contracts_count,
                'vehicles': vehicles_by_owner.get(u.id, []),
            }
            for u in qs
        ]

        return Response({'count': len(results), 'results': results})


class AdminContractListCreateView(APIView):
    """
    GET  /api/admin/contracts/?holder_id=<id>
    POST /api/admin/contracts/
    """

    permission_classes = [permissions.IsAuthenticated, IsAdminRole]

    def get(self, request):
        qs = Contract.objects.select_related('holder', 'vehicle').order_by('-id')

        holder_id = request.query_params.get('holder_id') or request.query_params.get('user_id')
        if holder_id:
            qs = qs.filter(holder_id=holder_id)

        data = AdminContractSerializer(qs, many=True).data
        return Response({'count': len(data), 'results': data})

    def post(self, request):
        holder_id = request.data.get('holder_id')
        if not holder_id:
            return Response(
                {'detail': "Le champ 'holder_id' est requis."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        holder = get_object_or_404(
            User,
            pk=holder_id,
            role=User.Role.ASSURE,
        )
        vehicle = get_object_or_404(
            Vehicle,
            pk=request.data.get('vehicle'),
            owner=holder,
        )

        payload = {
            **request.data,
            'vehicle': vehicle.id,
        }

        serializer = AdminContractSerializer(
            data=payload,
            context={'holder': holder, 'request': request},
        )
        serializer.is_valid(raise_exception=True)

        start_date = serializer.validated_data.get('start_date')
        end_date = serializer.validated_data.get('end_date')

        if start_date and end_date and end_date < start_date:
            return Response(
                {'detail': "La date d'échéance doit être postérieure ou égale à la date de début."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        if _has_overlapping_contract(vehicle, start_date, end_date):
            return Response(
                {'detail': 'Ce véhicule possède déjà un contrat couvrant cette période.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        contract = serializer.save(
            holder=holder,
            number=generate_contract_number(),
        )

        record_audit_log(
            request=request,
            category=AuditLog.Category.CONTRACT,
            level=AuditLog.Level.SUCCESS,
            action="Création et activation d'un contrat par l'administrateur",
            target_type="Contrat",
            target_id=contract.number,
            description=(
                f"Contrat {contract.number} créé pour {holder.email} "
                f"sur le véhicule #{vehicle.id}."
            ),
            metadata={
                "holder_id": holder.id,
                "holder_email": holder.email,
                "vehicle_id": vehicle.id,
                "formula": getattr(contract, 'formula', ''),
                "premium": str(getattr(contract, 'premium', '')),
                "start_date": str(contract.start_date),
                "end_date": str(contract.end_date),
                "status": getattr(contract, 'status', ''),
            },
        )

        return Response(
            AdminContractSerializer(contract).data,
            status=status.HTTP_201_CREATED,
        )


class AdminContractDetailView(APIView):
    """PATCH /api/admin/contracts/<pk>/"""

    permission_classes = [permissions.IsAuthenticated, IsAdminRole]

    def patch(self, request, pk):
        contract = get_object_or_404(
            Contract.objects.select_related('holder', 'vehicle'),
            pk=pk,
        )
        serializer = AdminContractSerializer(
            contract,
            data=request.data,
            partial=True,
            context={'holder': contract.holder, 'request': request},
        )
        serializer.is_valid(raise_exception=True)

        new_start = serializer.validated_data.get('start_date', contract.start_date)
        new_end = serializer.validated_data.get('end_date', contract.end_date)
        new_vehicle = serializer.validated_data.get('vehicle', contract.vehicle)

        if new_start and new_end and new_end < new_start:
            return Response(
                {'detail': "La date d'échéance doit être postérieure ou égale à la date de début."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        if _has_overlapping_contract(new_vehicle, new_start, new_end, exclude_pk=contract.pk):
            return Response(
                {'detail': 'Ce véhicule possède déjà un contrat couvrant cette période.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        updated_contract = serializer.save()

        record_audit_log(
            request=request,
            category=AuditLog.Category.CONTRACT,
            level=AuditLog.Level.INFO,
            action="Mise à jour d'un contrat par l'administrateur",
            target_type="Contrat",
            target_id=updated_contract.number,
            description=(
                f"Contrat {updated_contract.number} modifié pour {updated_contract.holder.email}."
            ),
            metadata={
                "updated_fields": list(request.data.keys()),
                "start_date": str(updated_contract.start_date),
                "end_date": str(updated_contract.end_date),
                "status": getattr(updated_contract, 'status', ''),
            },
        )

        return Response(AdminContractSerializer(updated_contract).data)