import re
from pathlib import Path

import cv2
import numpy as np
import pytesseract
from django.conf import settings
from PIL import Image, ImageOps, UnidentifiedImageError
from rest_framework import serializers

DEFAULT_TESSERACT = r'C:\Program Files\Tesseract-OCR\tesseract.exe'

MAX_SIZE = 5 * 1024 * 1024            # 5 Mo
ALLOWED_FORMATS = {'JPEG', 'PNG'}
MIN_WIDTH, MIN_HEIGHT = 400, 300

# Mots-clés (comparés après normalisation de l'arabe : sans accents, أ=ا, ة=ه, ى=ي)
CIN_FRONT_KEYWORDS = ['بطاقه', 'التعريف', 'الجمهوريه', 'التونسيه', 'الاسم', 'الولادة',
                      'IDENTIT', 'REPUBLIQUE', 'TUNISIENNE']
CIN_BACK_KEYWORDS = ['العنوان', 'المهنه', 'الام', 'اسم', 'لقب', 'ابن', 'بنت', 'نهج',
                     'شارع', 'طريق', 'ADRESSE', 'PROFESSION']
PERMIS_KEYWORDS = ['رخصه', 'سياقه', 'PERMIS', 'CONDUIRE']

CASCADE_PATH = Path(__file__).resolve().parent / 'haarcascade_frontalface_default.xml'
_face_detector = cv2.CascadeClassifier(str(CASCADE_PATH))


def _normalize(text):
    """Unifie les variantes de lettres arabes que l'OCR confond."""
    text = re.sub(r'[\u200e\u200f\u064b-\u065f\u0640]', '', text)   # marques invisibles, voyelles
    text = re.sub('[أإآ]', 'ا', text).replace('ة', 'ه').replace('ى', 'ي')
    return text.upper()


def _found(text, keywords):
    n = _normalize(text)
    return {k for k in keywords if _normalize(k) in n}


def _load_image(file):
    """Niveau 1 : vérifie que le fichier est une vraie image correcte."""
    if file.size > MAX_SIZE:
        raise serializers.ValidationError('Image trop lourde (5 Mo maximum).')
    try:
        Image.open(file).verify()
        file.seek(0)
        img = Image.open(file)
        img.load()
    except (UnidentifiedImageError, OSError):
        raise serializers.ValidationError("Le fichier n'est pas une image valide.")
    if img.format not in ALLOWED_FORMATS:
        raise serializers.ValidationError('Formats acceptés : JPEG ou PNG.')
    if img.width < MIN_WIDTH or img.height < MIN_HEIGHT:
        raise serializers.ValidationError('Image trop petite (minimum 400x300).')
    file.seek(0)
    return img.convert('RGB')


def _count_faces(img):
    gray = cv2.cvtColor(np.array(img), cv2.COLOR_RGB2GRAY)
    faces = _face_detector.detectMultiScale(
        gray, scaleFactor=1.1, minNeighbors=5, minSize=(60, 60))
    return len(faces)


def _ocr_text(img):
    """Lit le texte avec 3 réglages différents et regroupe le résultat."""
    img = img.copy()
    img.thumbnail((2000, 2000))
    if img.width < 1200:                         # agrandit les petites images
        ratio = 1200 / img.width
        img = img.resize((int(img.width * ratio), int(img.height * ratio)), Image.LANCZOS)
    gray = ImageOps.autocontrast(ImageOps.grayscale(img))
    pytesseract.pytesseract.tesseract_cmd = getattr(
        settings, 'TESSERACT_CMD', DEFAULT_TESSERACT)
    try:
        runs = [(img, 3), (gray, 6), (gray, 11)]
        return '\n'.join(
            pytesseract.image_to_string(v, lang='fra+ara', config=f'--psm {psm}')
            for v, psm in runs)
    except Exception as e:
        print('ERREUR OCR :', repr(e))           # visible dans le terminal du serveur
        raise serializers.ValidationError(
            'Vérification du document momentanément indisponible. Réessayez plus tard.')


def validate_profile_photo(file):
    if file is None:
        return file
    img = _load_image(file)
    faces = _count_faces(img)
    if faces == 0:
        raise serializers.ValidationError(
            'Aucun visage détecté. Envoyez une photo de vous, de face et bien éclairée.')
    if faces > 1:
        raise serializers.ValidationError('La photo doit contenir une seule personne.')
    file.seek(0)
    return file


def validate_cin_front(file):
    """Recto : au moins un mot-clé du recto, ou un numéro de 8 chiffres."""
    if file is None:
        return file
    text = _ocr_text(_load_image(file))
    kws = _found(text, CIN_FRONT_KEYWORDS)
    has_number = re.search(r'(?<!\d)\d{8}(?!\d)', text)
    print('CIN RECTO -> mots trouvés :', kws, '| numéro 8 chiffres :', bool(has_number))
    print('TEXTE LU (CIN RECTO) :', repr(text[:300]))
    if not (kws or has_number):
        raise serializers.ValidationError(
            "Ce document ne ressemble pas au recto d'une CIN. Envoyez une photo nette.")
    file.seek(0)
    return file


def validate_cin_back(file):
    """Verso : 2 mots-clés, ou 1 mot-clé + numéro de 8 chiffres."""
    if file is None:
        return file
    text = _ocr_text(_load_image(file))
    kws = _found(text, CIN_BACK_KEYWORDS)
    has_number = re.search(r'(?<!\d)\d{8}(?!\d)', text)
    print('CIN VERSO -> mots trouvés :', kws, '| numéro 8 chiffres :', bool(has_number))
    print('TEXTE LU (CIN VERSO) :', repr(text[:300]))
    if not (len(kws) >= 2 or (len(kws) >= 1 and has_number)):
        raise serializers.ValidationError(
            "Ce document ne ressemble pas au verso d'une CIN. Envoyez une photo nette.")
    file.seek(0)
    return file


def validate_permis(file):
    if file is None:
        return file
    text = _ocr_text(_load_image(file))
    kws = _found(text, PERMIS_KEYWORDS)
    print('PERMIS -> mots trouvés :', kws)
    print('TEXTE LU (PERMIS) :', repr(text[:300]))
    if not kws:
        raise serializers.ValidationError(
            "Ce document ne ressemble pas à un permis de conduire. Envoyez une photo nette.")
    file.seek(0)
    return file