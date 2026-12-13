from django.contrib import admin

from .models import Appointment, Claim, ClaimPhoto, Damage

admin.site.register(Claim)
admin.site.register(ClaimPhoto)
admin.site.register(Damage)
admin.site.register(Appointment)