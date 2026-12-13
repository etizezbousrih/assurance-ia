import re
import unicodedata

from django.core.cache import cache
from django.db.models import Avg

from .models import PriceRule

SEVERITY_MAP = {
    'legere': 'Faible', 'légère': 'Faible', 'faible': 'Faible',
    'moyenne': 'Moyenne',
    'grave': 'Élevée', 'elevee': 'Élevée', 'élevée': 'Élevée',
}
NOTE = 'Estimation indicative, non contractuelle'


def _parts():
    return cache.get_or_set(
        'pricing:parts',
        lambda: list(PriceRule.objects.order_by('part').values_list('part', flat=True).distinct()),
        60)


def _vehicles():
    return cache.get_or_set(
        'pricing:vehicles',
        lambda: list(PriceRule.objects.order_by('brand', 'model')
                     .values_list('brand', 'model').distinct()),
        60)


def _strip(text):
    t = unicodedata.normalize('NFD', text.lower())
    return ''.join(c for c in t if unicodedata.category(c) != 'Mn')


def _clean(text):
    """Pièces : sans accents, sans gauche/droite, 'pare-chocs' = 'pare-choc'."""
    t = re.sub(r'\b(gauche|droit|droite)\b', '', _strip(text))
    t = t.replace('pare-chocs', 'pare-choc').replace('pare chocs', 'pare-choc')
    t = t.replace('pare choc', 'pare-choc')
    return re.sub(r'\s+', ' ', t).strip()


def _name(text):
    """Marque / modèle : sans accents, espaces ni tirets ('C-Elysée' = 'c elysee')."""
    return re.sub(r'[^a-z0-9]', '', _strip(text))


def canonical_part(part):
    wanted = _clean(part)
    for known in _parts():
        if _clean(known) == wanted:
            return known
    return None


def find_vehicle(brand, model):
    """Retourne (marque, modèle, exact) tels qu'ils sont dans la table, ou None."""
    wb, wm = _name(brand), _name(model)
    known = [(b, m) for b, m in _vehicles() if _name(b) == wb]
    for b, m in known:
        if _name(m) == wm:
            return b, m, True
    best = None                      # ex. "Golf 7" -> "Golf" (plus long préfixe connu)
    for b, m in known:
        n = _name(m)
        if wm.startswith(n) and (best is None or len(n) > len(_name(best[1]))):
            best = (b, m)
    return (best[0], best[1], False) if best else None


def estimate(brand, model, part, severity):
    sev = SEVERITY_MAP.get(severity.strip().lower())
    if not sev:
        return {'found': False, 'reason': 'Gravité inconnue.', 'note': NOTE}

    canon = canonical_part(part)
    if not canon:
        return {'found': False, 'note': NOTE,
                'reason': "Pièce absente du barème : saisissez le coût manuellement."}

    match = find_vehicle(brand, model)
    if match:
        b, m, exact = match
        rule = PriceRule.objects.filter(brand=b, model=m, part=canon, severity=sev).first()
        if rule:
            note = NOTE if exact else f'{NOTE}. Modèle assimilé à {b} {m}.'
            return {'found': True, 'exact': exact, 'matched_model': f'{b} {m}',
                    'part': canon, 'category': rule.category,
                    'min': rule.price_min, 'max': rule.price_max, 'note': note}

    avg = PriceRule.objects.filter(part=canon, severity=sev).aggregate(
        lo=Avg('price_min'), hi=Avg('price_max'))
    if avg['lo'] is None:
        return {'found': False, 'reason': 'Aucun prix de référence.', 'note': NOTE}
    return {'found': True, 'exact': False, 'matched_model': None, 'part': canon,
            'category': None, 'min': round(avg['lo']), 'max': round(avg['hi']),
            'note': NOTE + '. Modèle absent du barème : moyenne de tous les modèles.'}