from django.db.models import Avg
from .models import PriceRule

# Mapping des 11 classes CarDD vers la gravité PriceRule.Severity
CLASS_TO_SEVERITY = {
    "scratches": PriceRule.Severity.LOW,
    "paint-chips": PriceRule.Severity.LOW,
    "minor-deformation": PriceRule.Severity.LOW,
    "detachment": PriceRule.Severity.MEDIUM,
    "moderate-deformation": PriceRule.Severity.MEDIUM,
    "flat-tire": PriceRule.Severity.MEDIUM,
    "side-mirror-crack": PriceRule.Severity.MEDIUM,
    "lamp-crack": PriceRule.Severity.MEDIUM,
    "car-part-crack": PriceRule.Severity.HIGH,
    "glass-crack": PriceRule.Severity.HIGH,
    "severe-deformation": PriceRule.Severity.HIGH,
}

# Mapping indicatif vers des noms de pièces (à aligner avec tes valeurs en base / seed_prix_reparations)
CLASS_TO_PART_HINTS = {
    "flat-tire": ["Pneu", "Roue"],
    "glass-crack": ["Pare-brise", "Vitre"],
    "lamp-crack": ["Phare", "Feu arrière", "Optique"],
    "side-mirror-crack": ["Rétroviseur"],
    "scratches": ["Carrosserie", "Pare-chocs", "Portière"],
    "paint-chips": ["Carrosserie", "Pare-chocs"],
    "minor-deformation": ["Carrosserie", "Pare-chocs", "Aile"],
    "moderate-deformation": ["Pare-chocs", "Portière", "Aile", "Capot"],
    "severe-deformation": ["Capot", "Portière", "Pare-chocs", "Aile"],
    "detachment": ["Pare-chocs", "Rétroviseur", "Baguettes"],
    "car-part-crack": ["Pare-chocs", "Aile", "Capot"],
}

from .services import NOTE, estimate


def estimer_depuis_detections(
    damages: list[dict],
    brand: str = "",
    model_name: str = "",
    preferred_part: str | None = None,
) -> dict:
    """Calcule l'estimation indicative (US-14) à partir des détections YOLOv8 (/detect)."""
    total_min = 0
    total_max = 0
    items = []

    for d in damages:
        cls_name = d.get("class", "")
        sev_enum = CLASS_TO_SEVERITY.get(cls_name, "Moyenne")
        severity = getattr(sev_enum, "value", str(sev_enum))

        part = preferred_part or (CLASS_TO_PART_HINTS.get(cls_name, [None])[0])
        if not part:
            items.append({
                "class": cls_name,
                "confidence": d.get("confidence"),
                "area_ratio": d.get("area_ratio"),
                "polygon": d.get("polygon"),
                "estimation": {
                    "found": False,
                    "reason": "Aucune pièce associée à cette classe.",
                    "note": NOTE,
                },
            })
            continue

        est = estimate(brand or "", model_name or "", part, severity)
        items.append({
            "class": cls_name,
            "confidence": d.get("confidence"),
            "area_ratio": d.get("area_ratio"),
            "polygon": d.get("polygon"),
            "estimation": est,
        })

        if est.get("found"):
            total_min += int(est["min"])
            total_max += int(est["max"])

    return {
        "estimated_min": total_min,
        "estimated_max": total_max,
        "estimated_average": round((total_min + total_max) / 2) if (total_min or total_max) else 0,
        "note": NOTE,
        "items": items,
    }