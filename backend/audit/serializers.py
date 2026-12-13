# serializers.py
from rest_framework import serializers
from .models import AuditLog


class AuditLogSerializer(serializers.ModelSerializer):
    class Meta:
        model = AuditLog
        fields = [
            'id',
            'actor_email',
            'actor_role',
            'category',
            'level',
            'action',
            'target_type',
            'target_id',
            'description',
            'metadata',
            'ip_address',
            'created_at',
        ]