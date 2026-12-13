
import os
from typing import List

import cv2
import numpy as np

from fastapi import FastAPI, File, HTTPException, UploadFile
from ultralytics import YOLO


app = FastAPI(
    title="CarDD Damage Detection API",
    version="1.3"
)

MODEL_PATH = os.getenv("MODEL_PATH", "best.pt")

# Chargement du modèle YOLO
model = YOLO(MODEL_PATH)


# =====================================================
# CORRESPONDANCE ENTRE LES DOMMAGES ET LES PIÈCES
# =====================================================

DAMAGE_PARTS = {
    "lamp-crack": [
        "Phare avant",
        "Feu arrière"
    ],

    "glass-crack": [
        "Pare-brise",
        "Vitre latérale",
        "Lunette arrière"
    ],

    "car-part-crack": [
        "Pare-chocs",
        "Capot",
        "Aile"
    ],

    "scratches": [
        "Carrosserie",
        "Portière",
        "Pare-chocs",
        "Capot",
        "Aile"
    ],

    "paint-chips": [
        "Carrosserie",
        "Capot",
        "Pare-chocs"
    ],

    "minor-deformation": [
        "Carrosserie",
        "Aile",
        "Pare-chocs"
    ],

    "moderate-deformation": [
        "Pare-chocs",
        "Capot",
        "Aile",
        "Portière"
    ],

    "severe-deformation": [
        "Pare-chocs",
        "Capot",
        "Aile",
        "Portière"
    ],

    "detachment": [
        "Pare-chocs",
        "Rétroviseur",
        "Baguette de carrosserie"
    ],

    "flat-tire": [
        "Pneu",
        "Roue"
    ],

    "side-mirror-crack": [
        "Rétroviseur"
    ],
}


def get_possible_parts(damage_class: str) -> list:
    """
    Retourne les pièces susceptibles d'être concernées
    par le type de dommage détecté.

    Attention : cette correspondance est indicative.
    Elle ne confirme pas la localisation exacte du dommage.
    """

    return DAMAGE_PARTS.get(
        damage_class,
        ["Pièce non identifiée"]
    )


# =====================================================
# ANALYSE D'UNE IMAGE
# =====================================================

def analyze_image_bytes(contents: bytes) -> dict:

    nparr = np.frombuffer(contents, np.uint8)

    img = cv2.imdecode(
        nparr,
        cv2.IMREAD_COLOR
    )

    if img is None:
        raise HTTPException(
            status_code=400,
            detail="Image illisible ou corrompue"
        )

    h, w = img.shape[:2]

    # Prédiction YOLO
    results = model.predict(
        source=img,
        conf=0.15,
        iou=0.45,
        imgsz=1024,
        max_det=100,
        retina_masks=True,
        verbose=False
    )

    result = results[0]

    damages = []

    # Extraction des masques
    if result.masks is not None and result.boxes is not None:

        for i, polygon_points in enumerate(result.masks.xy):

            cls_id = int(result.boxes.cls[i].item())

            confidence = float(
                result.boxes.conf[i].item()
            )

            # Nom de la classe
            damage_class = model.names[cls_id]

            # Pièces potentiellement concernées
            possible_parts = get_possible_parts(
                damage_class
            )

            # Conversion du polygone
            poly_np = np.array(
                polygon_points,
                dtype=np.float32
            )

            # Surface du dommage
            area_px = (
                float(cv2.contourArea(poly_np))
                if len(poly_np) >= 3
                else 0.0
            )

            # Pourcentage de surface dans l'image
            area_ratio = (
                area_px / float(w * h)
                if w * h > 0
                else 0.0
            )

            damages.append({

                "class": damage_class,

                "damage_label": damage_class.replace(
                    "-", " "
                ).capitalize(),

                "possible_parts": possible_parts,

                "part_identification": "indicative",

                "confidence": round(confidence, 3),

                "area_px": round(area_px, 1),

                "area_ratio": round(area_ratio, 4),

                # Contour précis pour Flutter
                "polygon": [
                    [
                        round(float(x), 1),
                        round(float(y), 1)
                    ]
                    for x, y in polygon_points
                ]
            })

    return {

        "image_width": w,

        "image_height": h,

        "count": len(damages),

        "damages": damages
    }


# =====================================================
# VÉRIFICATION DU SERVICE
# =====================================================

@app.get("/health")
def health():

    return {
        "status": "ok",
        "model_loaded": True,
        "classes": model.names,
        "number_of_classes": len(model.names)
    }


# =====================================================
# DÉTECTION D'UNE SEULE PHOTO
# =====================================================

@app.post("/detect")
async def detect(file: UploadFile = File(...)):

    if (
        not file.content_type
        or not file.content_type.startswith("image/")
    ):

        raise HTTPException(
            status_code=400,
            detail="Le fichier envoyé doit être une image"
        )

    contents = await file.read()

    return analyze_image_bytes(contents)


# =====================================================
# DÉTECTION DE PLUSIEURS PHOTOS
# =====================================================

@app.post("/detect-batch")
async def detect_batch(files: List[UploadFile] = File(...)):

    if not files:

        raise HTTPException(
            status_code=400,
            detail="Aucune photo fournie"
        )

    items = []

    for f in files:

        if (
            not f.content_type
            or not f.content_type.startswith("image/")
        ):

            raise HTTPException(
                status_code=400,
                detail=f"Fichier invalide : {f.filename}"
            )

        data = await f.read()

        analysis = analyze_image_bytes(data)

        items.append({
            "filename": f.filename,
            **analysis
        })

    total_damages = sum(
        item["count"]
        for item in items
    )

    return {

        "photos_count": len(items),

        "total_damages": total_damages,

        "results": items
    }
