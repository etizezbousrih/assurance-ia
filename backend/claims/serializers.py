from django.utils import timezone
from rest_framework import serializers

from contracts.models import Contract
from pricing.services import estimate

from .models import Appointment, Claim, ClaimPhoto, Damage


def _first_attr(obj, names, default=None):
    for name in names:
        if hasattr(obj, name):
            val = getattr(obj, name)
            if val not in (None, ''):
                return val
    return default


class DamageSerializer(serializers.ModelSerializer):
    damage_type_label = serializers.CharField(
        source='get_damage_type_display', read_only=True
    )
    severity_label = serializers.CharField(
        source='get_severity_display', read_only=True
    )
    status_label = serializers.CharField(
        source='get_status_display', read_only=True
    )
    reference = serializers.SerializerMethodField()

    class Meta:
        model = Damage
        fields = [
            'id',
            'claim',
            'part',
            'damage_type',
            'damage_type_label',
            'severity',
            'severity_label',
            'confidence',
            'cost_min',
            'cost_max',
            'source',
            'status',
            'status_label',
            'modified_by_expert',
            'reference',
        ]
        read_only_fields = [
            'id',
            'claim',
            'confidence',
            'source',
            'modified_by_expert',
        ]

    def get_reference(self, obj):
        """Tarif du barème pour (marque, modèle du véhicule, pièce, gravité)."""
        v = obj.claim.vehicle
        return estimate(v.brand, v.model, obj.part, obj.severity)

    def validate(self, attrs):
        cost_min = attrs.get('cost_min', getattr(self.instance, 'cost_min', 0))
        cost_max = attrs.get('cost_max', getattr(self.instance, 'cost_max', 0))
        if cost_min > cost_max:
            raise serializers.ValidationError(
                'Le coût minimum doit être inférieur ou égal au coût maximum.'
            )
        return attrs


class AppointmentSerializer(serializers.ModelSerializer):
    status_label = serializers.CharField(
        source='get_status_display', read_only=True
    )

    class Meta:
        model = Appointment
        fields = ['id', 'scheduled_at', 'location', 'status', 'status_label']


class ClaimPhotoSerializer(serializers.ModelSerializer):
    class Meta:
        model = ClaimPhoto
        fields = ['id', 'image', 'angle']


class ClaimDecisionSerializer(serializers.Serializer):
    """Observations et montant retenu par l'expert."""

    expert_notes = serializers.CharField(required=False, allow_blank=True)
    final_amount = serializers.DecimalField(
        max_digits=10, decimal_places=2, required=False, min_value=0
    )


class ClaimListSerializer(serializers.ModelSerializer):
    status_label = serializers.CharField(
        source='get_status_display', read_only=True
    )
    collision_type = serializers.SerializerMethodField()
    insured_name = serializers.SerializerMethodField()
    vehicle_label = serializers.SerializerMethodField()
    expert_name = serializers.SerializerMethodField()
    damages_count = serializers.SerializerMethodField()
    pending_damages = serializers.SerializerMethodField()
    estimate_range = serializers.SerializerMethodField()
    appointments = AppointmentSerializer(many=True, read_only=True)

    class Meta:
        model = Claim
        fields = [
            'id',
            'number',
            'status',
            'status_label',
            'expert',
            'expert_name',
            'insured_name',
            'vehicle_label',
            'collision_type',
            'accident_date',
            'created_at',
            'damages_count',
            'pending_damages',
            'estimate_range',
            'appointments',
            'expert_notes',
            'final_amount',
        ]

    def get_collision_type(self, obj):
        return _first_attr(obj, ('collision_type', 'shock_type', 'type_choc'), '')

    def get_insured_name(self, obj):
        return obj.insured.get_full_name() or obj.insured.email

    def get_vehicle_label(self, obj):
        v = obj.vehicle
        return f'{v.brand} {v.model} ({v.plate_number})'

    def get_expert_name(self, obj):
        if not obj.expert:
            return ''
        return obj.expert.get_full_name() or obj.expert.email

    def get_damages_count(self, obj):
        return len([d for d in obj.damages.all() if d.status != 'rejete'])

    def get_pending_damages(self, obj):
        return len([d for d in obj.damages.all() if d.status == 'a_valider'])

    def get_estimate_range(self, obj):
        ds = [d for d in obj.damages.all() if d.status != 'rejete']
        return {
            'min': float(sum(d.cost_min for d in ds)),
            'max': float(sum(d.cost_max for d in ds)),
        }


class ClaimDetailSerializer(ClaimListSerializer):
    description = serializers.SerializerMethodField()
    vehicles_involved = serializers.SerializerMethodField()
    insured = serializers.SerializerMethodField()
    vehicle = serializers.SerializerMethodField()
    contract = serializers.SerializerMethodField()
    third_party = serializers.SerializerMethodField()
    location = serializers.SerializerMethodField()
    estimate = serializers.SerializerMethodField()
    photos = ClaimPhotoSerializer(many=True, read_only=True)
    damages = DamageSerializer(many=True, read_only=True)

    class Meta(ClaimListSerializer.Meta):
        fields = ClaimListSerializer.Meta.fields + [
            'description',
            'vehicles_involved',
            'insured',
            'vehicle',
            'contract',
            'third_party',
            'location',
            'estimate',
            'photos',
            'damages',
            'expert_notes',
            'final_amount',
            'processed_at',
        ]

    def _media_url(self, file_field):
        if not file_field:
            return None
        try:
            url = file_field.url
        except Exception:
            return None
        request = self.context.get('request')
        return request.build_absolute_uri(url) if request else url

    def get_description(self, obj):
        return _first_attr(obj, ('description', 'circumstances', 'details'), '')

    def get_vehicles_involved(self, obj):
        return _first_attr(obj, ('vehicles_involved', 'nb_vehicles'), 1)

    def get_insured(self, obj):
        u = obj.insured
        return {
            'id': u.id,
            'name': u.get_full_name() or u.email,
            'email': u.email,
            'phone': getattr(u, 'phone', ''),
            'is_verified': getattr(u, 'is_verified', False),
            'photo': self._media_url(getattr(u, 'photo', None)),
            'cin_front': self._media_url(getattr(u, 'cin_front', None)),
            'cin_back': self._media_url(getattr(u, 'cin_back', None)),
            'permis_image': self._media_url(getattr(u, 'permis_image', None)),
            'previous_claims': Claim.objects.filter(insured=u)
            .exclude(pk=obj.pk)
            .count(),
        }

    def get_vehicle(self, obj):
        v = obj.vehicle
        return {
            'brand': v.brand,
            'model': v.model,
            'plate_number': v.plate_number,
            'year': v.year,
            'vin': v.vin,
        }

    def _find_fallback_contract(self, obj):
        if not obj.insured_id:
            return None
        field_names = {f.name for f in Contract._meta.get_fields()}
        owner_field = next(
            (
                name
                for name in (
                    'holder',
                    'insured',
                    'assure',
                    'policyholder',
                    'user',
                    'client',
                    'owner',
                )
                if name in field_names
            ),
            None,
        )
        if not owner_field:
            return None

        qs = Contract.objects.filter(**{owner_field: obj.insured})
        if obj.vehicle_id and 'vehicle' in field_names:
            vehicle_qs = qs.filter(vehicle=obj.vehicle)
            if vehicle_qs.exists():
                qs = vehicle_qs

        order_by = []
        for col in ('end_date', 'id'):
            if col in field_names:
                order_by.append(f'-{col}')
        if not order_by:
            order_by = ['-pk']
        return qs.order_by(*order_by).first()

    def get_contract(self, obj):
        c = getattr(obj, 'contract', None)
        if not c:
            try:
                c = self._find_fallback_contract(obj)
            except Exception:
                c = None
        if not c:
            return None

        today = timezone.now().date()
        is_active = getattr(c, 'is_active', None)
        if is_active is None:
            start_ok = not c.start_date or c.start_date <= today
            end_ok = not c.end_date or c.end_date >= today
            is_active = start_ok and end_ok

        return {
            'number': getattr(c, 'number', ''),
            'formula': c.get_formula_display()
            if hasattr(c, 'get_formula_display')
            else getattr(c, 'formula', ''),
            'guarantees': getattr(c, 'guarantees', []),
            'start_date': getattr(c, 'start_date', None),
            'end_date': getattr(c, 'end_date', None),
            'is_active': bool(is_active),
        }

    def get_third_party(self, obj):
        name = _first_attr(
            obj, ('third_party_name', 'tiers_name', 'third_party_driver')
        )
        plate = _first_attr(
            obj, ('third_party_plate', 'tiers_plate', 'third_party_plate_number')
        )
        insurer = _first_attr(
            obj, ('third_party_insurer', 'tiers_insurer', 'third_party_insurance')
        )
        if not any([name, plate, insurer]):
            return None
        return {
            'name': name or '',
            'plate_number': plate or '',
            'insurer': insurer or '',
        }

    def get_location(self, obj):
        lat = _first_attr(obj, ('latitude', 'lat'))
        lng = _first_attr(obj, ('longitude', 'lng', 'lon'))
        address = _first_attr(obj, ('address', 'location_address', 'lieu'), '')
        timestamp = _first_attr(obj, ('accident_date', 'incident_date', 'created_at'))
        return {
            'latitude': float(lat) if lat is not None else None,
            'longitude': float(lng) if lng is not None else None,
            'address': address,
            'timestamp': timestamp,
        }

    def get_estimate(self, obj):
        """Fourchette totale, sans les dommages rejetés. Estimation indicative."""
        damages = [d for d in obj.damages.all() if d.status != 'rejete']
        return {
            'min': float(sum(d.cost_min for d in damages)),
            'max': float(sum(d.cost_max for d in damages)),
            'note': 'Estimation indicative, non contractuelle',
        }