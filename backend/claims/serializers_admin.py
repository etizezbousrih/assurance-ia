from datetime import date

from rest_framework import serializers

from accounts.models import User
from accounts.serializers import check_password_rules
from contracts.models import Contract
from vehicles.models import Vehicle

from .serializers import ClaimDetailSerializer, ClaimListSerializer


def person_name(user):
    return (user.get_full_name() or user.email) if user else None


class AdminUserSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, required=False)
    full_name = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = ['id', 'email', 'first_name', 'last_name', 'full_name', 'phone', 'role',
                  'is_active', 'is_approved', 'is_verified', 'license_number',
                  'date_joined', 'password']
        read_only_fields = ['id', 'date_joined']

    def get_full_name(self, obj):
        return person_name(obj)

    def validate_password(self, value):
        return check_password_rules(value)

    def validate(self, attrs):
        request = self.context.get('request')
        if self.instance and request and self.instance.pk == request.user.pk:
            if (attrs.get('is_active') is False
                    or attrs.get('role', self.instance.role) != self.instance.role):
                raise serializers.ValidationError(
                    'Vous ne pouvez pas désactiver votre propre compte ni changer votre rôle.')
        if not self.instance and not attrs.get('password'):
            raise serializers.ValidationError({'password': 'Le mot de passe est obligatoire.'})
        return attrs

    def create(self, validated_data):
        password = validated_data.pop('password')
        return User.objects.create_user(password=password, **validated_data)

    def update(self, instance, validated_data):
        password = validated_data.pop('password', None)
        user = super().update(instance, validated_data)
        if password:
            user.set_password(password)
            user.save()
        return user


class AdminVehicleSerializer(serializers.ModelSerializer):
    owner_name = serializers.SerializerMethodField()

    class Meta:
        model = Vehicle
        fields = ['id', 'brand', 'model', 'plate_number', 'year', 'owner', 'owner_name']

    def get_owner_name(self, obj):
        return person_name(obj.owner)


class AdminContractSerializer(serializers.ModelSerializer):
    holder_name = serializers.SerializerMethodField()
    vehicle_label = serializers.SerializerMethodField()
    formula_label = serializers.CharField(source='get_formula_display', read_only=True)
    is_active = serializers.BooleanField(read_only=True)
    days_left = serializers.SerializerMethodField()

    class Meta:
        model = Contract
        fields = ['id', 'number', 'holder', 'holder_name', 'vehicle', 'vehicle_label',
                  'formula', 'formula_label', 'guarantees', 'premium',
                  'start_date', 'end_date', 'is_active', 'days_left']
        read_only_fields = ['id', 'number']

    def get_holder_name(self, obj):
        return person_name(obj.holder)

    def get_vehicle_label(self, obj):
        v = obj.vehicle
        return f'{v.brand} {v.model} ({v.plate_number})'

    def get_days_left(self, obj):
        return (obj.end_date - date.today()).days

    def validate_premium(self, value):
        if value <= 0:
            raise serializers.ValidationError('La prime doit être positive.')
        return value

    def validate(self, attrs):
        inst = self.instance
        start = attrs.get('start_date', getattr(inst, 'start_date', None))
        end = attrs.get('end_date', getattr(inst, 'end_date', None))
        holder = attrs.get('holder', getattr(inst, 'holder', None))
        vehicle = attrs.get('vehicle', getattr(inst, 'vehicle', None))
        if start and end and end <= start:
            raise serializers.ValidationError(
                {'end_date': "L'échéance doit être postérieure à la date de début."})
        if holder and holder.role != 'assure':
            raise serializers.ValidationError({'holder': "Le titulaire doit être un assuré."})
        if holder and vehicle and vehicle.owner_id != holder.id:
            raise serializers.ValidationError(
                {'vehicle': "Ce véhicule n'appartient pas à l'assuré choisi."})
        return attrs

    def create(self, validated_data):
        year = date.today().year
        n = Contract.objects.filter(number__startswith=f'CTR-{year}-').count() + 1
        while Contract.objects.filter(number=f'CTR-{year}-{n:04d}').exists():
            n += 1
        return Contract.objects.create(number=f'CTR-{year}-{n:04d}', **validated_data)


class AdminClaimListSerializer(ClaimListSerializer):
    expert_name = serializers.SerializerMethodField()

    class Meta(ClaimListSerializer.Meta):
        fields = ClaimListSerializer.Meta.fields + ['expert', 'expert_name']

    def get_expert_name(self, obj):
        return person_name(obj.expert)


class AdminClaimDetailSerializer(ClaimDetailSerializer):
    expert_name = serializers.SerializerMethodField()

    class Meta(ClaimDetailSerializer.Meta):
        fields = ClaimDetailSerializer.Meta.fields + ['expert', 'expert_name']

    def get_expert_name(self, obj):
        return person_name(obj.expert)