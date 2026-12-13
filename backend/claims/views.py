import base64
from datetime import timedelta
import io
import json
import os
from pathlib import Path

from django.apps import apps
from django.conf import settings
from django.contrib.auth import get_user_model
from django.db import transaction
from django.http import HttpResponse
from django.shortcuts import get_object_or_404
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.lib.utils import ImageReader
from reportlab.pdfgen import canvas
from reportlab.platypus import Paragraph, Table, TableStyle
from rest_framework import permissions, status
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import Appointment, Claim, ClaimPhoto, Damage
from .serializers import ClaimDetailSerializer, ClaimListSerializer

User = get_user_model()

WRITABLE_CLAIM_FIELDS = {
    'status',
    'accident_date',
    'collision_type',
    'description',
    'vehicles_involved',
    'latitude',
    'longitude',
    'address',
    'third_party_name',
    'third_party_plate',
    'third_party_insurer',
    'expert_notes',
    'final_amount',
}

ASSURE_WRITABLE_CLAIM_FIELDS = {
    'accident_date',
    'collision_type',
    'description',
    'vehicles_involved',
    'latitude',
    'longitude',
    'address',
    'third_party_name',
    'third_party_plate',
    'third_party_insurer',
}

CLAIM_FIELD_ALIASES = {
    'collision_type': ('collision_type', 'shock_type', 'type_choc'),
    'address': ('address', 'location_address', 'lieu'),
    'latitude': ('latitude', 'lat'),
    'longitude': ('longitude', 'lng', 'lon'),
    'third_party_name': ('third_party_name', 'tiers_name', 'third_party_driver'),
    'third_party_plate': ('third_party_plate', 'tiers_plate', 'third_party_plate_number'),
    'third_party_insurer': ('third_party_insurer', 'tiers_insurer', 'third_party_insurance'),
}


def _find_background_image():
    """Cherche mobile_app/assets/assurance.png ou assets/assurance.png autour du projet."""
    roots = [
        Path(settings.BASE_DIR),
        Path(settings.BASE_DIR).parent,
        Path(__file__).resolve().parent,
        Path(__file__).resolve().parent.parent,
        Path(__file__).resolve().parent.parent.parent,
    ]
    for base in roots:
        for rel in (
            Path("mobile_app") / "assets" / "assurance.png",
            Path("assets") / "assurance.png",
            Path("static") / "images" / "assurance.png",
        ):
            candidate = base / rel
            if candidate.is_file():
                return str(candidate)
    return None


def _draw_cover_background(pdf, bg_path, width, height, alpha=0.10):
    """Dessine l'image en filigrane proportionnel couvrant toute la page A4."""
    if not bg_path:
        return
    try:
        bg_img = ImageReader(bg_path)
        img_w, img_h = bg_img.getSize()
        if not img_w or not img_h:
            return
        scale = max(width / float(img_w), height / float(img_h))
        draw_w = img_w * scale
        draw_h = img_h * scale
        x = (width - draw_w) / 2.0
        y = (height - draw_h) / 2.0

        pdf.saveState()
        if hasattr(pdf, "setFillAlpha"):
            pdf.setFillAlpha(alpha)
        pdf.drawImage(
            bg_img,
            x,
            y,
            width=draw_w,
            height=draw_h,
            preserveAspectRatio=False,
            mask="auto",
        )
        pdf.restoreState()
    except Exception:
        pass


def _parse_accident_date(raw_date):
    if not raw_date:
        return timezone.now()
    if hasattr(raw_date, 'year'):
        dt = raw_date
    else:
        dt = parse_datetime(str(raw_date).strip())
        if dt is None:
            return timezone.now()
    if timezone.is_naive(dt):
        return timezone.make_aware(dt, timezone.get_current_timezone())
    return dt


def _parse_scheduled_at(raw_dt):
    if not raw_dt:
        return None
    if hasattr(raw_dt, 'year'):
        dt = raw_dt
    else:
        dt = parse_datetime(str(raw_dt).strip())
        if dt is None:
            return None
    if timezone.is_naive(dt):
        return timezone.make_aware(dt, timezone.get_current_timezone())
    return dt


def _extract_writable_data(raw_data, allowed_fields=None):
    source_fields = allowed_fields if allowed_fields is not None else WRITABLE_CLAIM_FIELDS
    cleaned = {}
    for key in source_fields:
        if key in raw_data and raw_data[key] is not None:
            val = raw_data[key]
            if key in {'vehicles_involved', 'latitude', 'longitude', 'final_amount'} and val == '':
                continue
            cleaned[key] = val
    return cleaned


def _normalize_claim_payload(raw_data, allowed_fields=None):
    cleaned = _extract_writable_data(raw_data, allowed_fields=allowed_fields)

    for target, keys in CLAIM_FIELD_ALIASES.items():
        if allowed_fields is not None and target not in allowed_fields:
            continue
        if target not in cleaned or cleaned[target] == '':
            for k in keys:
                if k in raw_data and raw_data[k] not in (None, ''):
                    cleaned[target] = raw_data[k]
                    break

    for str_field in (
        'collision_type',
        'description',
        'address',
        'third_party_name',
        'third_party_plate',
        'third_party_insurer',
    ):
        if str_field in cleaned and isinstance(cleaned[str_field], str):
            cleaned[str_field] = cleaned[str_field].strip()

    if 'accident_date' in cleaned:
        cleaned['accident_date'] = _parse_accident_date(cleaned['accident_date'])

    for coord in ('latitude', 'longitude'):
        if coord in cleaned:
            try:
                cleaned[coord] = float(cleaned[coord])
            except (TypeError, ValueError):
                cleaned.pop(coord, None)

    if 'vehicles_involved' in cleaned:
        try:
            cleaned['vehicles_involved'] = int(cleaned['vehicles_involved'])
        except (TypeError, ValueError):
            cleaned.pop('vehicles_involved', None)

    if 'final_amount' in cleaned:
        try:
            cleaned['final_amount'] = float(cleaned['final_amount'])
        except (TypeError, ValueError):
            cleaned.pop('final_amount', None)

    return cleaned


def _parse_damages_input(raw_data):
    raw_damages = (
        raw_data.get('damages')
        or raw_data.get('ai_damages')
        or raw_data.get('detections')
    )
    if isinstance(raw_damages, str) and raw_damages.strip():
        try:
            raw_damages = json.loads(raw_damages)
        except Exception:
            return []
    return raw_damages if isinstance(raw_damages, list) else []


def _save_claim_photos_and_damages(request, claim, data):
    files = []
    for key in ('photos', 'images', 'files'):
        files.extend(request.FILES.getlist(key))
    if not files and request.FILES:
        files.extend(request.FILES.values())

    angles = data.get('angles')
    if isinstance(angles, str) and angles.strip():
        try:
            angles = json.loads(angles)
        except Exception:
            angles = []
    if not isinstance(angles, list):
        angles = []

    for idx, f in enumerate(files):
        angle = angles[idx] if idx < len(angles) else (data.get('angle') or '')
        ClaimPhoto.objects.create(
            claim=claim,
            image=f,
            angle=str(angle)[:30],
        )

    valid_types = {choice[0] for choice in Damage.DamageType.choices}
    valid_severities = {choice[0] for choice in Damage.Severity.choices}

    for item in _parse_damages_input(data):
        if not isinstance(item, dict):
            continue
        part = str(item.get('part') or item.get('piece') or '').strip()
        if not part:
            continue

        damage_type = str(
            item.get('damage_type') or item.get('type') or Damage.DamageType.DENT
        ).strip()
        if damage_type not in valid_types:
            damage_type = Damage.DamageType.DENT

        severity = str(
            item.get('severity') or item.get('gravite') or Damage.Severity.MODERATE
        ).strip()
        if severity not in valid_severities:
            severity = Damage.Severity.MODERATE

        try:
            confidence = float(item.get('confidence') or 0.0)
        except (TypeError, ValueError):
            confidence = 0.0

        Damage.objects.create(
            claim=claim,
            part=part[:60],
            damage_type=damage_type,
            severity=severity,
            confidence=confidence,
            source=Damage.Source.AI,
            status=Damage.Status.PENDING,
        )


def _resolve_waiting_status():
    """Statut 'en attente' tant qu'aucun expert n'est affecté."""
    for attr in ('RECEIVED', 'PENDING', 'DECLARED'):
        if hasattr(Claim.Status, attr):
            return getattr(Claim.Status, attr)
    return 'recu'


def _resolve_in_progress_status():
    """Statut 'en cours de traitement' une fois l'expert affecté."""
    for attr in ('IN_PROGRESS', 'PROCESSING', 'ASSIGNED'):
        if hasattr(Claim.Status, attr):
            return getattr(Claim.Status, attr)
    return 'en_cours'


def _resolve_completed_status():
    """Statut 'traité' une fois l'expertise signée et transmise."""
    for attr in ('PROCESSED', 'COMPLETED', 'TREATED', 'DONE', 'CLOSED'):
        if hasattr(Claim.Status, attr):
            return getattr(Claim.Status, attr)
    return 'traite'


def _resolve_appointment_status():
    if hasattr(Appointment, 'Status'):
        for attr in ('CONFIRMED', 'SCHEDULED', 'PENDING'):
            if hasattr(Appointment.Status, attr):
                return getattr(Appointment.Status, attr)
    return None


def _create_appointment_for_claim(claim, scheduled_at=None, location=None, expert=None):
    target_dt = scheduled_at or (timezone.now() + timedelta(days=2)).replace(
        hour=10, minute=0, second=0, microsecond=0
    )
    default_loc = getattr(claim, 'address', '') or 'Lieu de l’accident'
    target_loc = (str(location).strip() if location else '') or default_loc

    appt_fields = {f.name for f in Appointment._meta.get_fields()}
    kwargs = {
        'claim': claim,
        'scheduled_at': target_dt,
        'location': target_loc,
    }
    appt_status = _resolve_appointment_status()
    if 'status' in appt_fields and appt_status is not None:
        kwargs['status'] = appt_status
    if 'expert' in appt_fields and expert is not None:
        kwargs['expert'] = expert

    return Appointment.objects.create(**kwargs)


def _apply_expert_decision_fields(claim, data):
    """Enregistre les observations et le montant final retenu si fournis."""
    claim_field_names = {f.name for f in Claim._meta.get_fields()}
    update_fields = []

    if 'expert_notes' in claim_field_names and 'expert_notes' in data and data['expert_notes'] is not None:
        claim.expert_notes = str(data['expert_notes']).strip()
        update_fields.append('expert_notes')

    if 'final_amount' in claim_field_names and 'final_amount' in data and data['final_amount'] not in (None, ''):
        try:
            claim.final_amount = float(data['final_amount'])
            update_fields.append('final_amount')
        except (TypeError, ValueError):
            pass

    if update_fields:
        if 'updated_at' in claim_field_names:
            update_fields.append('updated_at')
        claim.save(update_fields=list(dict.fromkeys(update_fields)))


def _is_admin_user(user):
    user_role = getattr(user, 'role', None)
    return bool(
        user.is_staff
        or user.is_superuser
        or (isinstance(user_role, str) and user_role.lower() == 'admin')
    )


def _is_expert_user(user):
    user_role = getattr(user, 'role', None)
    return bool(isinstance(user_role, str) and user_role.lower() == 'expert')


def _can_manage_claim_as_expert(user, claim):
    if _is_admin_user(user):
        return True
    if not _is_expert_user(user):
        return False
    expert_id = getattr(claim, 'expert_id', None)
    return expert_id is None or expert_id == user.id


def _format_user_display(user):
    if not user:
        return "—"
    full_name = ""
    if hasattr(user, "get_full_name"):
        full_name = (user.get_full_name() or "").strip()
    if not full_name:
        for attr in ("full_name", "name", "username", "email"):
            val = getattr(user, attr, None)
            if val:
                full_name = str(val).strip()
                break
    email = getattr(user, "email", None)
    if full_name and email and full_name != email:
        return f"{full_name} ({email})"
    return full_name or "—"


def _format_user_phone(user):
    if not user:
        return "—"
    for attr in ("phone", "phone_number", "telephone", "mobile"):
        val = getattr(user, attr, None)
        if val and str(val).strip():
            return str(val).strip()
    return "—"


class AssureClaimListCreateView(APIView):
    """GET /api/claims/ : dossiers de l'assuré connecté ; POST /api/claims/ : création/soumission."""

    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        qs = (
            Claim.objects.filter(insured=request.user)
            .select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments')
            .order_by('-created_at')
        )
        return Response(
            ClaimListSerializer(qs, many=True, context={'request': request}).data
        )

    def _find_model(self, candidates):
        for app_label, model_name in candidates:
            try:
                model = apps.get_model(app_label, model_name)
                if model is not None:
                    return model
            except LookupError:
                continue
        return None

    def _resolve_vehicle_and_contract(self, request, data):
        vehicle_obj = None
        contract_obj = None

        raw_vehicle = data.get('vehicle_id') or data.get('vehicle')
        raw_contract = data.get('contract_id') or data.get('contract')

        VehicleModel = self._find_model([
            ('claims', 'Vehicle'),
            ('vehicles', 'Vehicle'),
            ('contracts', 'Vehicle'),
        ])
        ContractModel = self._find_model([
            ('claims', 'Contract'),
            ('contracts', 'Contract'),
            ('policies', 'Contract'),
        ])

        if ContractModel is not None:
            if isinstance(raw_contract, int) or (
                isinstance(raw_contract, str) and raw_contract.isdigit()
            ):
                contract_obj = ContractModel.objects.filter(pk=int(raw_contract)).first()
            elif isinstance(raw_contract, dict) and raw_contract.get('id'):
                contract_obj = ContractModel.objects.filter(pk=raw_contract['id']).first()

        if VehicleModel is not None:
            if isinstance(raw_vehicle, int) or (
                isinstance(raw_vehicle, str) and raw_vehicle.isdigit()
            ):
                vehicle_obj = VehicleModel.objects.filter(pk=int(raw_vehicle)).first()
            elif isinstance(raw_vehicle, dict) and raw_vehicle.get('id'):
                vehicle_obj = VehicleModel.objects.filter(pk=raw_vehicle['id']).first()

            if vehicle_obj is None:
                for filter_kwargs in (
                    {'insured': request.user},
                    {'holder': request.user},
                    {'owner': request.user},
                    {'user': request.user},
                    {'contract__holder': request.user},
                    {'contract__insured': request.user},
                ):
                    try:
                        vehicle_obj = VehicleModel.objects.filter(**filter_kwargs).first()
                        if vehicle_obj is not None:
                            break
                    except Exception:
                        continue

            if vehicle_obj is None:
                vehicle_obj = VehicleModel.objects.first()

        if contract_obj is None and vehicle_obj is not None:
            for attr in ('contract', 'policy'):
                if hasattr(vehicle_obj, attr) and getattr(vehicle_obj, attr) is not None:
                    contract_obj = getattr(vehicle_obj, attr)
                    break

        if contract_obj is None and ContractModel is not None:
            contract_fields = {f.name for f in ContractModel._meta.get_fields()}
            for owner_field in ('holder', 'insured', 'user', 'client', 'owner'):
                if owner_field in contract_fields:
                    qs = ContractModel.objects.filter(**{owner_field: request.user})
                    if vehicle_obj is not None and 'vehicle' in contract_fields:
                        v_qs = qs.filter(vehicle=vehicle_obj)
                        if v_qs.exists():
                            qs = v_qs
                    order_by = [f'-{col}' for col in ('end_date', 'id') if col in contract_fields] or ['-pk']
                    contract_obj = qs.order_by(*order_by).first()
                    if contract_obj is not None:
                        break

        return vehicle_obj, contract_obj

    def post(self, request):
        data = request.data.copy()
        vehicle_obj, contract_obj = self._resolve_vehicle_and_contract(request, data)
        if vehicle_obj is None:
            return Response(
                {'detail': "Aucun véhicule trouvé pour associer au sinistre."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        payload = _normalize_claim_payload(data, allowed_fields=ASSURE_WRITABLE_CLAIM_FIELDS)
        claim_field_names = {f.name for f in Claim._meta.get_fields()}

        model_kwargs = {
            'insured': request.user,
            'vehicle': vehicle_obj,
            'accident_date': payload.get('accident_date') or timezone.now(),
            'status': _resolve_waiting_status(),
        }

        for field, val in payload.items():
            if field in claim_field_names and field != 'status':
                model_kwargs[field] = val

        if 'contract' in claim_field_names and contract_obj is not None:
            model_kwargs['contract'] = contract_obj
        if 'expert' in claim_field_names:
            model_kwargs['expert'] = None

        with transaction.atomic():
            claim = Claim.objects.create(**model_kwargs)
            _save_claim_photos_and_damages(request, claim, data)

        return Response(
            ClaimDetailSerializer(claim, context={'request': request}).data,
            status=status.HTTP_201_CREATED,
        )


class AssureClaimDetailView(APIView):
    """GET / PATCH /api/claims/<pk>/ : détail ou mise à jour d'un dossier de l'assuré."""

    permission_classes = [permissions.IsAuthenticated]

    def get_object(self, request, pk):
        return get_object_or_404(
            Claim.objects.select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments'),
            pk=pk,
            insured=request.user,
        )

    def get(self, request, pk):
        claim = self.get_object(request, pk)
        return Response(
            ClaimDetailSerializer(claim, context={'request': request}).data
        )

    def patch(self, request, pk):
        claim = self.get_object(request, pk)
        payload = _normalize_claim_payload(request.data, allowed_fields=ASSURE_WRITABLE_CLAIM_FIELDS)

        claim_field_names = {f.name for f in Claim._meta.get_fields()}
        updated_fields = []
        for field, val in payload.items():
            if field in claim_field_names:
                setattr(claim, field, val)
                updated_fields.append(field)

        with transaction.atomic():
            if updated_fields:
                if hasattr(claim, 'updated_at'):
                    updated_fields.append('updated_at')
                claim.save(update_fields=list(dict.fromkeys(updated_fields)))
            _save_claim_photos_and_damages(request, claim, request.data)

        return Response(
            ClaimDetailSerializer(claim, context={'request': request}).data
        )


class AssureClaimSubmitExpertView(APIView):
    """POST /api/claims/<pk>/submit-expert/ : soumet le dossier (reste en attente tant qu'aucun expert n'est affecté)."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request, pk):
        claim = get_object_or_404(Claim, pk=pk, insured=request.user)
        payload = _normalize_claim_payload(request.data, allowed_fields=ASSURE_WRITABLE_CLAIM_FIELDS)

        for field, val in payload.items():
            if hasattr(claim, field):
                setattr(claim, field, val)

        if getattr(claim, 'expert_id', None) is None:
            claim.status = _resolve_waiting_status()
        else:
            claim.status = _resolve_in_progress_status()

        if hasattr(claim, 'processed_at'):
            claim.processed_at = timezone.now()

        with transaction.atomic():
            claim.save()
            _save_claim_photos_and_damages(request, claim, request.data)

        try:
            data = ClaimDetailSerializer(claim, context={'request': request}).data
            return Response(data, status=status.HTTP_200_OK)
        except Exception as exc:
            return Response(
                {
                    'id': claim.id,
                    'number': claim.number,
                    'status': claim.status,
                    'expert_id': claim.expert_id,
                    'serializer_warning': str(exc),
                },
                status=status.HTTP_200_OK,
            )


class ExpertClaimAppointmentCreateView(APIView):
    """
    POST  /api/claims/<pk>/appointments/ : crée un rendez-vous + décision/observations.
    PATCH /api/claims/<pk>/appointments/ : met à jour la date/lieu du rendez-vous + décision/observations.
    """

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request, pk):
        claim = get_object_or_404(Claim, pk=pk)
        if not _can_manage_claim_as_expert(request.user, claim):
            return Response(
                {'detail': "Action réservée à l'expert affecté au dossier ou à l'administrateur."},
                status=status.HTTP_403_FORBIDDEN,
            )

        dt = _parse_scheduled_at(request.data.get('scheduled_at'))
        if dt is None:
            return Response(
                {'detail': 'Date et heure du rendez-vous invalides (scheduled_at).'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        claim_field_names = {f.name for f in Claim._meta.get_fields()}
        with transaction.atomic():
            if 'expert' in claim_field_names and claim.expert_id is None and _is_expert_user(request.user):
                claim.expert = request.user
                claim.save(update_fields=['expert'])
            _create_appointment_for_claim(
                claim=claim,
                scheduled_at=dt,
                location=request.data.get('location'),
                expert=request.user,
            )
            _apply_expert_decision_fields(claim, request.data)

        claim = (
            Claim.objects.select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments')
            .get(pk=claim.pk)
        )
        return Response(
            ClaimDetailSerializer(claim, context={'request': request}).data,
            status=status.HTTP_201_CREATED,
        )

    def patch(self, request, pk):
        claim = get_object_or_404(Claim, pk=pk)
        if not _can_manage_claim_as_expert(request.user, claim):
            return Response(
                {'detail': "Action réservée à l'expert affecté au dossier ou à l'administrateur."},
                status=status.HTTP_403_FORBIDDEN,
            )

        appt_id = request.data.get('appointment_id') or request.data.get('id')

        qs = Appointment.objects.filter(claim=claim).order_by('-id')
        appt = qs.filter(pk=appt_id).first() if appt_id else qs.first()
        if appt is None:
            return Response(
                {'detail': 'Aucun rendez-vous trouvé à modifier pour ce sinistre.'},
                status=status.HTTP_404_NOT_FOUND,
            )

        appt_update_fields = []
        if 'scheduled_at' in request.data and request.data['scheduled_at']:
            dt = _parse_scheduled_at(request.data['scheduled_at'])
            if dt is None:
                return Response(
                    {'detail': 'Date et heure du rendez-vous invalides (scheduled_at).'},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            appt.scheduled_at = dt
            appt_update_fields.append('scheduled_at')

        if 'location' in request.data and str(request.data['location']).strip():
            appt.location = str(request.data['location']).strip()
            appt_update_fields.append('location')

        with transaction.atomic():
            if appt_update_fields:
                appt.save(update_fields=appt_update_fields)
            _apply_expert_decision_fields(claim, request.data)

        claim = (
            Claim.objects.select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments')
            .get(pk=claim.pk)
        )
        return Response(
            ClaimDetailSerializer(claim, context={'request': request}).data,
            status=status.HTTP_200_OK,
        )


class ExpertClaimSignReportView(APIView):
    """POST /api/claims/<pk>/sign-report/ : signe et valide le rapport d'expertise."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request, pk):
        claim = get_object_or_404(
            Claim.objects.select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments'),
            pk=pk,
        )

        if not _can_manage_claim_as_expert(request.user, claim):
            return Response(
                {'detail': "Action réservée à l'expert affecté au dossier ou à l'administrateur."},
                status=status.HTTP_403_FORBIDDEN,
            )

        signer_name = (
            request.data.get('signer_name')
            or request.data.get('signature_name')
            or request.data.get('signed_by')
            or ''
        ).strip()
        if not signer_name:
            signer_name = _format_user_display(request.user)

        signature_data = (
            request.data.get('signature_image')
            or request.data.get('signature_data')
            or ''
        ).strip()

        claim_field_names = {f.name for f in Claim._meta.get_fields()}

        with transaction.atomic():
            _apply_expert_decision_fields(claim, request.data)

            if 'expert' in claim_field_names and claim.expert_id is None and _is_expert_user(request.user):
                claim.expert = request.user

            if 'status' in claim_field_names and request.data.get('mark_completed', True):
                claim.status = _resolve_completed_status()

            update_fields = []
            if 'expert' in claim_field_names:
                update_fields.append('expert')
            if 'status' in claim_field_names:
                update_fields.append('status')
            if 'expert_signed' in claim_field_names:
                claim.expert_signed = True
                update_fields.append('expert_signed')
            if 'signed_by' in claim_field_names:
                claim.signed_by = signer_name
                update_fields.append('signed_by')
            if 'signature_image' in claim_field_names and signature_data:
                claim.signature_image = signature_data
                update_fields.append('signature_image')
            if 'signed_at' in claim_field_names:
                claim.signed_at = timezone.now()
                update_fields.append('signed_at')
            if 'processed_at' in claim_field_names:
                claim.processed_at = timezone.now()
                update_fields.append('processed_at')
            if 'updated_at' in claim_field_names:
                update_fields.append('updated_at')

            if update_fields:
                claim.save(update_fields=list(dict.fromkeys(update_fields)))

        claim.refresh_from_db()
        return Response(
            ClaimDetailSerializer(claim, context={'request': request}).data,
            status=status.HTTP_200_OK,
        )


class ClaimExpertiseReportPdfView(APIView):
    """GET /api/claims/<pk>/expertise-report/pdf/ : télécharge le rapport d'expertise en PDF."""

    permission_classes = [permissions.IsAuthenticated]

    def perform_content_negotiation(self, request, force=False):
        # La réponse est toujours un PDF : on ignore l'en-tête Accept du client
        # (le mobile envoie « application/pdf », ce qui provoquait une erreur 406).
        renderer = self.get_renderers()[0]
        return (renderer, renderer.media_type)

    def get(self, request, pk):
        claim = get_object_or_404(
            Claim.objects.select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments'),
            pk=pk,
        )

        role = getattr(request.user, 'role', None)
        is_owner = getattr(claim, 'insured_id', None) == request.user.id
        is_expert_or_admin = (
            _is_admin_user(request.user)
            or (isinstance(role, str) and role.lower() == 'expert')
            or getattr(claim, 'expert_id', None) == request.user.id
        )
        if not (is_owner or is_expert_or_admin):
            return Response(
                {'detail': "Accès non autorisé à ce rapport d'expertise."},
                status=status.HTTP_403_FORBIDDEN,
            )

        latest_appt = claim.appointments.order_by('-scheduled_at', '-id').first()
        rdv_date_str = "—"
        rdv_loc_str = getattr(claim, 'address', None) or "—"
        if latest_appt is not None:
            if getattr(latest_appt, 'scheduled_at', None):
                local_dt = timezone.localtime(latest_appt.scheduled_at)
                rdv_date_str = local_dt.strftime("%d/%m/%Y à %H:%M")
            if getattr(latest_appt, 'location', None):
                rdv_loc_str = latest_appt.location
        else:
            raw_q_dt = request.query_params.get('scheduled_at')
            parsed_q_dt = _parse_scheduled_at(raw_q_dt) if raw_q_dt else None
            if parsed_q_dt is not None:
                rdv_date_str = timezone.localtime(parsed_q_dt).strftime("%d/%m/%Y à %H:%M")
            raw_q_loc = (request.query_params.get('location') or '').strip()
            if raw_q_loc:
                rdv_loc_str = raw_q_loc

        insured = getattr(claim, 'insured', None)
        expert = getattr(claim, 'expert', None)

        insured_name = _format_user_display(insured)
        insured_phone = _format_user_phone(insured)

        signed_by_val = getattr(claim, 'signed_by', None) or ""
        expert_name = signed_by_val.strip() or _format_user_display(expert)
        expert_phone = _format_user_phone(expert)

        claim_ref = getattr(claim, 'number', None) or f"SIN-{claim.pk}"
        observations = (getattr(claim, 'expert_notes', None) or "").strip() or "Aucune observation renseignée."
        final_amt = getattr(claim, 'final_amount', None)
        amount_str = f"{final_amt} DT" if final_amt not in (None, "") else "—"

        signed_at_val = getattr(claim, 'signed_at', None)
        signed_date_str = (
            timezone.localtime(signed_at_val).strftime("%d/%m/%Y à %H:%M")
            if signed_at_val
            else timezone.localtime(timezone.now()).strftime("%d/%m/%Y à %H:%M")
        )

        bg_path = _find_background_image()

        buffer = io.BytesIO()
        pdf = canvas.Canvas(buffer, pagesize=A4)
        width, height = A4

        def draw_page_decorations():
            pdf.setFillColor(colors.HexColor("#ffffff"))
            pdf.rect(0, 0, width, height, stroke=0, fill=1)

            _draw_cover_background(pdf, bg_path, width, height, alpha=0.10)

            pdf.setFillColor(colors.HexColor("#0f294a"))
            pdf.rect(0, height - 88, width, 88, stroke=0, fill=1)

            pdf.setFillColor(colors.white)
            pdf.setFont("Helvetica-Bold", 16)
            pdf.drawString(40, height - 42, "ASSURANCE IA")
            pdf.setFont("Helvetica-Bold", 11)
            pdf.drawString(40, height - 62, "RAPPORT D'EXPERTISE AUTOMOBILE SIGNÉ")

            pdf.setFont("Helvetica", 9)
            pdf.drawRightString(width - 40, height - 42, f"Réf. {claim_ref}")
            pdf.drawRightString(width - 40, height - 58, f"Statut : {getattr(claim, 'status', '—')}")

            pdf.setStrokeColor(colors.HexColor("#cbd5e1"))
            pdf.setLineWidth(0.8)
            pdf.line(40, 42, width - 40, 42)
            pdf.setFillColor(colors.HexColor("#64748b"))
            pdf.setFont("Helvetica", 8.5)
            pdf.drawString(40, 26, f"Réf. {claim_ref}  •  Signé le {signed_date_str}")
            pdf.drawRightString(width - 40, 26, "Document généré par Assurance IA")

        draw_page_decorations()

        table_data = [
            ["Assuré", insured_name],
            ["Téléphone assuré", insured_phone],
            ["Expert", expert_name],
            ["Téléphone expert", expert_phone],
            ["Date du rendez-vous", rdv_date_str],
            ["Localisation", rdv_loc_str],
            ["Montant final retenu", amount_str],
        ]

        info_table = Table(table_data, colWidths=[165, width - 245])
        info_table.setStyle(
            TableStyle(
                [
                    ("BACKGROUND", (0, 0), (0, -1), colors.Color(0.945, 0.961, 0.976, alpha=0.88)),
                    ("BACKGROUND", (1, 0), (1, -1), colors.Color(1, 1, 1, alpha=0.82)),
                    ("TEXTCOLOR", (0, 0), (0, -1), colors.HexColor("#334155")),
                    ("TEXTCOLOR", (1, 0), (1, -1), colors.HexColor("#0f172a")),
                    ("FONTNAME", (0, 0), (0, -1), "Helvetica-Bold"),
                    ("FONTNAME", (1, 0), (1, -1), "Helvetica"),
                    ("FONTSIZE", (0, 0), (-1, -1), 10),
                    ("ALIGN", (0, 0), (-1, -1), "LEFT"),
                    ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                    ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#cbd5e1")),
                    ("TOPPADDING", (0, 0), (-1, -1), 7),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
                    ("LEFTPADDING", (0, 0), (-1, -1), 10),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 10),
                ]
            )
        )

        _, table_h = info_table.wrapOn(pdf, width - 80, height)
        table_top_y = height - 112
        info_table.drawOn(pdf, 40, table_top_y - table_h)

        y = table_top_y - table_h - 24

        styles = getSampleStyleSheet()
        obs_style = styles["Normal"]
        obs_style.fontName = "Helvetica"
        obs_style.fontSize = 10
        obs_style.leading = 14
        obs_style.textColor = colors.HexColor("#1e293b")

        pdf.setFillColor(colors.HexColor("#0f294a"))
        pdf.setFont("Helvetica-Bold", 11)
        pdf.drawString(40, y, "Observations de l'expert")
        y -= 10

        obs_para = Paragraph(observations.replace("\n", "<br/>"), obs_style)
        obs_box = Table([[obs_para]], colWidths=[width - 80])
        obs_box.setStyle(
            TableStyle(
                [
                    ("BACKGROUND", (0, 0), (-1, -1), colors.Color(0.973, 0.980, 0.988, alpha=0.85)),
                    ("BOX", (0, 0), (-1, -1), 0.6, colors.HexColor("#cbd5e1")),
                    ("TOPPADDING", (0, 0), (-1, -1), 10),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 10),
                    ("LEFTPADDING", (0, 0), (-1, -1), 12),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 12),
                ]
            )
        )
        _, obs_h = obs_box.wrapOn(pdf, width - 80, y)
        if y - obs_h < 60:
            pdf.showPage()
            draw_page_decorations()
            y = height - 115
            obs_box.wrapOn(pdf, width - 80, y)
        obs_box.drawOn(pdf, 40, y - obs_h)
        y = y - obs_h - 24

        if y < 125:
            pdf.showPage()
            draw_page_decorations()
            y = height - 115

        pdf.setFillColor(colors.HexColor("#0f294a"))
        pdf.setFont("Helvetica-Bold", 11)
        pdf.drawString(40, y, "Signature électronique de l'expert")
        y -= 16

        pdf.setFillColor(colors.HexColor("#334155"))
        pdf.setFont("Helvetica", 10)
        pdf.drawString(40, y, f"Signataire : {expert_name}  —  Date : {signed_date_str}")
        y -= 12

        raw_sig = getattr(claim, "signature_image", "") or ""
        sig_drawn = False
        if raw_sig:
            try:
                b64_part = raw_sig.split(",", 1)[1] if "," in raw_sig else raw_sig
                img_bytes = base64.b64decode(b64_part)
                sig_img = ImageReader(io.BytesIO(img_bytes))
                sig_h = 65
                sig_w = 180
                if y - sig_h < 52:
                    pdf.showPage()
                    draw_page_decorations()
                    y = height - 125
                pdf.setFillColor(colors.Color(1, 1, 1, alpha=0.88))
                pdf.setStrokeColor(colors.HexColor("#cbd5e1"))
                pdf.rect(40, y - sig_h, sig_w, sig_h, stroke=1, fill=1)
                pdf.drawImage(sig_img, 46, y - sig_h + 4, width=sig_w - 12, height=sig_h - 8, mask="auto")
                sig_drawn = True
            except Exception:
                sig_drawn = False

        if not sig_drawn:
            pdf.setFont("Helvetica-Oblique", 10)
            pdf.drawString(40, y - 16, f"Signé électroniquement par {expert_name}")

        pdf.save()
        pdf_bytes = buffer.getvalue()
        buffer.close()

        response = HttpResponse(pdf_bytes, content_type="application/pdf")
        response["Content-Length"] = str(len(pdf_bytes))
        response["Content-Disposition"] = f'attachment; filename="rapport_expertise_{claim_ref}.pdf"'
        return response


class AdminClaimListView(APIView):
    """GET /api/claims/admin/ : liste des dossiers soumis pour le dashboard admin."""

    permission_classes = [permissions.IsAuthenticated]

    def get(self, request):
        if not _is_admin_user(request.user):
            return Response(
                {'detail': "Accès réservé à l'administrateur."},
                status=status.HTTP_403_FORBIDDEN,
            )

        qs = Claim.objects.all()
        if hasattr(Claim, 'Status') and hasattr(Claim.Status, 'DECLARED'):
            qs = qs.exclude(status=Claim.Status.DECLARED)

        status_filter = request.query_params.get('status')
        if status_filter:
            qs = qs.filter(status=status_filter)

        qs = (
            qs.select_related('insured', 'vehicle', 'contract', 'expert')
            .prefetch_related('damages', 'photos', 'appointments')
            .order_by('-created_at')
        )
        return Response(
            ClaimListSerializer(qs, many=True, context={'request': request}).data
        )


class AdminClaimAssignExpertView(APIView):
    """POST /api/claims/<pk>/assign-expert/ : affecte un expert et passe le sinistre en cours de traitement."""

    permission_classes = [permissions.IsAuthenticated]

    def post(self, request, pk):
        if not _is_admin_user(request.user):
            return Response(
                {'detail': "Accès réservé à l'administrateur."},
                status=status.HTTP_403_FORBIDDEN,
            )

        claim = get_object_or_404(Claim, pk=pk)
        expert_id = request.data.get('expert_id') or request.data.get('expert')
        if not expert_id:
            return Response(
                {'detail': 'expert_id requis.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        expert = User.objects.filter(pk=expert_id).first()
        if not expert:
            return Response(
                {'detail': 'Expert introuvable.'},
                status=status.HTTP_404_NOT_FOUND,
            )

        claim.expert = expert
        claim.status = _resolve_in_progress_status()
        update_fields = ['expert', 'status']
        if hasattr(claim, 'assigned_at'):
            claim.assigned_at = timezone.now()
            update_fields.append('assigned_at')
        claim.save(update_fields=update_fields)

        return Response(
            ClaimDetailSerializer(claim, context={'request': request}).data,
            status=status.HTTP_200_OK,
        )