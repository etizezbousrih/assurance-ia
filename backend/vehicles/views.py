from rest_framework import generics, permissions
from rest_framework.exceptions import ValidationError
from .models import Vehicle
from .serializers import VehicleSerializer


class VehicleListCreateView(generics.ListCreateAPIView):
    serializer_class = VehicleSerializer
    permission_classes = [permissions.IsAuthenticated]

    def get_queryset(self):
        return Vehicle.objects.filter(owner=self.request.user).order_by('-created_at')

    def perform_create(self, serializer):
        serializer.save(owner=self.request.user)


class VehicleDetailView(generics.RetrieveUpdateDestroyAPIView):
    serializer_class = VehicleSerializer
    permission_classes = [permissions.IsAuthenticated]

    def get_queryset(self):
        return Vehicle.objects.filter(owner=self.request.user)

    def perform_update(self, serializer):
        vehicle = self.get_object()
        # Exemple : si un contrat actif existe, bloquer le changement d'immatriculation
        has_active_contract = getattr(vehicle, 'contracts', None)
        if has_active_contract and vehicle.contracts.filter(status='ACTIVE').exists():
            new_plate = serializer.validated_data.get('plate_number')
            if new_plate and new_plate != vehicle.plate_number:
                raise ValidationError({
                    'plate_number': "Impossible de modifier l'immatriculation d'un véhicule lié à un contrat actif."
                })
        serializer.save()