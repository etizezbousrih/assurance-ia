from rest_framework import serializers
from vehicles.models import Vehicle
from .models import Contract


class ContractSerializer(serializers.ModelSerializer):

    holder = serializers.PrimaryKeyRelatedField(read_only=True)

    vehicle = serializers.PrimaryKeyRelatedField(
        queryset=Vehicle.objects.all()
    )

    formula_label = serializers.CharField(
        source='get_formula_display',
        read_only=True
    )

    is_active = serializers.BooleanField(read_only=True)

    status = serializers.CharField(read_only=True)

    class Meta:
        model = Contract
        fields = [
            'id',
            'number',
            'holder',
            'vehicle',
            'formula',
            'formula_label',
            'guarantees',
            'premium',
            'start_date',
            'end_date',
            'is_active',
            'status',
            'created_at',
        ]

        read_only_fields = [
            'id',
            'number',
            'holder',
            'created_at',
            'is_active',
            'status',
        ]

    def validate_vehicle(self, vehicle):
        request = self.context.get('request')

        if request and vehicle.owner_id != request.user.id:
            raise serializers.ValidationError(
                "Vous ne pouvez pas utiliser un véhicule appartenant à un autre utilisateur."
            )

        return vehicle

    def validate(self, data):
        start_date = data.get(
            'start_date',
            getattr(self.instance, 'start_date', None)
        )

        end_date = data.get(
            'end_date',
            getattr(self.instance, 'end_date', None)
        )

        if start_date and end_date and end_date < start_date:
            raise serializers.ValidationError({
                'end_date': "La date de fin doit être après la date de début."
            })

        return data


class AdminContractSerializer(serializers.ModelSerializer):

    holder = serializers.PrimaryKeyRelatedField(read_only=True)

    vehicle = serializers.PrimaryKeyRelatedField(
        queryset=Vehicle.objects.all()
    )

    formula_label = serializers.CharField(
        source='get_formula_display',
        read_only=True
    )

    is_active = serializers.BooleanField(read_only=True)

    status = serializers.CharField(read_only=True)

    class Meta:
        model = Contract
        fields = [
            'id',
            'number',
            'holder',
            'vehicle',
            'formula',
            'formula_label',
            'guarantees',
            'premium',
            'start_date',
            'end_date',
            'is_active',
            'status',
            'created_at',
        ]

        read_only_fields = [
            'id',
            'number',
            'holder',
            'created_at',
            'is_active',
            'status',
        ]

    def validate(self, data):
        holder = self.context.get('holder') or getattr(self.instance, 'holder', None)
        vehicle = data.get('vehicle', getattr(self.instance, 'vehicle', None))

        if holder and vehicle and vehicle.owner_id != holder.id:
            raise serializers.ValidationError({
                'vehicle': "Ce véhicule n'appartient pas à l'assuré sélectionné."
            })

        start_date = data.get(
            'start_date',
            getattr(self.instance, 'start_date', None)
        )

        end_date = data.get(
            'end_date',
            getattr(self.instance, 'end_date', None)
        )

        if start_date and end_date and end_date < start_date:
            raise serializers.ValidationError({
                'end_date': "La date de fin doit être après la date de début."
            })

        return data