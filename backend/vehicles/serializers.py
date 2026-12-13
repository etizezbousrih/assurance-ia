from rest_framework import serializers
from .models import Vehicle


class VehicleSerializer(serializers.ModelSerializer):
    owner = serializers.PrimaryKeyRelatedField(read_only=True)
    insurance_company_display = serializers.CharField(
        source='get_insurance_company_display',
        read_only=True,
    )

    class Meta:
        model = Vehicle
        fields = [
            'id',
            'owner',
            'brand',
            'model',
            'plate_number',
            'year',
            'vin',
            'insurance_company',
            'insurance_company_display',
            'insurance_agency',
            'registration_card',
            'created_at',
        ]
        read_only_fields = ['id', 'owner', 'insurance_company_display', 'created_at']

    def validate_plate_number(self, value):
        return value.strip().upper()

    def validate_brand(self, value):
        return value.strip()

    def validate_model(self, value):
        return value.strip()

    def validate_vin(self, value):
        return value.strip().upper()

    def validate_insurance_agency(self, value):
        return value.strip()