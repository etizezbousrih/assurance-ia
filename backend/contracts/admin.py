
from django.contrib import admin
from .models import Contract


@admin.register(Contract)
class ContractAdmin(admin.ModelAdmin):

    list_display = (
        'number',
        'holder',
        'vehicle',
        'formula',
        'premium',
        'start_date',
        'end_date',
    )

    list_filter = (
        'formula',
        'start_date',
        'end_date',
    )

    search_fields = (
        'number',
        'holder__email',
        'vehicle__plate_number',
    )
