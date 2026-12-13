from rest_framework import serializers

from .models import PriceRule


class PriceRuleSerializer(serializers.ModelSerializer):
    class Meta:
        model = PriceRule
        fields = [
            'id',
            'brand',
            'model',
            'category',
            'part',
            'severity',
            'price_min',
            'price_max',
            'image_url',
            'updated_at',
        ]
        read_only_fields = ['id', 'updated_at']

    def validate(self, attrs):
        lo = attrs.get('price_min', getattr(self.instance, 'price_min', 0))
        hi = attrs.get('price_max', getattr(self.instance, 'price_max', 0))
        if lo > hi:
            raise serializers.ValidationError(
                'Le prix minimum doit être inférieur ou égal au prix maximum.'
            )
        return attrs