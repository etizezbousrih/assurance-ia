from django.apps import apps
from django.contrib.auth import get_user_model
from rest_framework import status
from rest_framework.test import APITestCase
from rest_framework_simplejwt.tokens import RefreshToken


def _get_vehicle_model():
    for app_label, model_name in (
        ("claims", "Vehicle"),
        ("vehicles", "Vehicle"),
        ("contracts", "Vehicle"),
    ):
        try:
            model = apps.get_model(app_label, model_name)
            if model is not None:
                return model
        except LookupError:
            continue
    return None


class AssureClaimCreateTests(APITestCase):
    def setUp(self):
        User = get_user_model()
        self.user = User.objects.filter(email="hadillajili@gmail.com").first()
        if self.user is None:
            self.user = User.objects.create_user(
                email="hadillajili@gmail.com",
                password="Hadillajili@22",
                is_active=True,
            )
        else:
            self.user.set_password("Hadillajili@22")
            self.user.is_active = True
            self.user.save()

        VehicleModel = _get_vehicle_model()
        self.vehicle = None
        if VehicleModel is not None:
            field_names = {
                f.name
                for f in VehicleModel._meta.get_fields()
                if getattr(f, "concrete", False)
            }
            kwargs = {}
            if "brand" in field_names:
                kwargs["brand"] = "Peugeot"
            if "model" in field_names:
                kwargs["model"] = "208"
            if "plate_number" in field_names:
                kwargs["plate_number"] = "145 TUN 2101"
            elif "registration_number" in field_names:
                kwargs["registration_number"] = "145 TUN 2101"
            if "year" in field_names:
                kwargs["year"] = 2020
            for owner_field in ("insured", "owner", "user"):
                if owner_field in field_names:
                    kwargs[owner_field] = self.user
                    break

            self.vehicle = VehicleModel.objects.create(**kwargs)

        refresh = RefreshToken.for_user(self.user)
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {refresh.access_token}")

    def test_create_claim_returns_201_and_resolves_vehicle(self):
        payload = {
            "status": "declare",
            "accident_date": "2026-05-12T12:00:00Z",
            "vehicle": {"brand": "Peugeot", "model": "208"},
            "circumstances": {
                "shock_type": "Choc arrière",
                "involved_vehicles": 2,
                "description": "Test automatique Django",
            },
        }

        response = self.client.post("/api/claims/", data=payload, format="json")

        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(response.data["insured"]["email"], "hadillajili@gmail.com")
        self.assertIsNotNone(response.data["vehicle"])