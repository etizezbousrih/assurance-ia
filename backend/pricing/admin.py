from django.contrib import admin

from .models import PriceRule


@admin.register(PriceRule)
class PriceRuleAdmin(admin.ModelAdmin):
    list_display = ('brand', 'model', 'part', 'severity', 'price_min', 'price_max')
    list_filter = ('brand', 'severity')
    search_fields = ('brand', 'model', 'part')