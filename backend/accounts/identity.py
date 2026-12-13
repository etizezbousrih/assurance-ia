"""
Contrôle d'un document d'identité (CIN recto / verso, permis de conduire).

Utilisé par UserSerializer.validate() : une seule fonction à appeler,
check_document(fichier, type, groupes_de_noms) -> message d'erreur ou None.

  - vérifie que c'est une vraie image, assez grande ;
  - lit le texte (OCR) et vérifie que c'est bien une CIN ou un permis ;
  - pour la CIN (recto) : numéro à 8 chiffres obligatoire ;
  - pour la CIN (recto) et le permis : le nom et le prénom doivent
    correspondre à ceux du compte, écrits en français OU en arabe
    (comparaison mot par mot, pas « contient »).

Dépendances :  pip install pytesseract pillow  + programme Tesseract (ara, fra, eng).
Réglages optionnels dans settings.py :
    TESSERACT_CMD = r"C:\\Program Files\\Tesseract-OCR\\tesseract.exe"
    IDENTITY_OCR_REQUIRED = True   # False uniquement en développement
"""
import io
import re
import unicodedata
from difflib import SequenceMatcher

from django.conf import settings
from PIL import Image, ImageOps

MAX_FILE_BYTES = 8 * 1024 * 1024
MIN_WIDTH, MIN_HEIGHT = 600, 380
ALLOWED_FORMATS = {'JPEG', 'PNG', 'WEBP'}
NAME_THRESHOLD = 0.88  # 1 = identique ; tolère une petite erreur de lecture de l'OCR

# À ajuster avec vos vraies cartes.
CIN_KEYWORDS = [
    'بطاقة التعريف الوطنية', 'التعريف', 'الوطنية',
    "carte nationale d'identite", "carte d'identite", 'identite nationale',
    'national identity', 'identity card',
]
CIN_BACK_KEYWORDS = [
    'العنوان', 'المهنة', 'تاريخ', 'الام', 'الأب', 'الاب',
    'adresse', 'profession', 'delivree', 'mere',
]
PERMIS_KEYWORDS = [
    'رخصة', 'سياقة', 'permis de conduire', 'permis', 'conduire',
    'driving licence', "driver's license", 'driving license',
]


class IdentityUnavailable(Exception):
    """L'OCR n'est pas utilisable sur le serveur (pytesseract / Tesseract absent)."""


# ---------------------------------------------------------------------------
#  Texte : normalisation et comparaison (partie pure, sans OCR)
# ---------------------------------------------------------------------------
_ARABIC_DIACRITICS = re.compile('[\u064B-\u065F\u0670\u0640]')


def normalize(text):
    text = unicodedata.normalize('NFKD', text or '')
    text = ''.join(ch for ch in text if not unicodedata.combining(ch))
    text = _ARABIC_DIACRITICS.sub('', text)
    text = (text.replace('أ', 'ا').replace('إ', 'ا').replace('آ', 'ا')
            .replace('ى', 'ي').replace('ة', 'ه'))
    text = text.lower().replace("'", ' ').replace('’', ' ')
    text = re.sub(r'[^0-9a-z\u0600-\u06FF]+', ' ', text)
    return re.sub(r'\s+', ' ', text).strip()


def _tokens(text):
    return [t for t in normalize(text).split(' ') if t]


def count_keywords(text, keywords):
    norm = normalize(text)
    return sum(1 for kw in keywords if normalize(kw) and normalize(kw) in norm)


def _missing_tokens(ocr_tokens, text, threshold):
    """Mots de `text` introuvables (mot entier, petite tolérance OCR) dans le texte lu."""
    missing = []
    for token in _tokens(text):
        if len(token) < 2:
            continue
        best = 0.0
        for cand in ocr_tokens:
            if cand == token:
                best = 1.0
                break
            if len(token) <= 3 or abs(len(cand) - len(token)) > 2:
                continue  # noms courts : égalité stricte seulement
            best = max(best, SequenceMatcher(None, token, cand).ratio())
        if best < threshold:
            missing.append(token)
    return missing


def find_name_problems(ocr_text, name_groups, threshold=NAME_THRESHOLD):
    """
    name_groups : [[prénom en français, prénom en arabe], [nom en français, nom en arabe]]
    Un groupe est valide si UNE de ses écritures (française OU arabe) est
    retrouvée en entier sur le document. Retourne les groupes non retrouvés.
    """
    ocr_tokens = _tokens(ocr_text)
    problems = []
    for group in name_groups:
        variants = [v for v in group if v and str(v).strip()]
        if not variants:
            continue
        if not any(not _missing_tokens(ocr_tokens, v, threshold) for v in variants):
            problems.append(variants[0])
    return problems


# ---------------------------------------------------------------------------
#  Image et OCR
# ---------------------------------------------------------------------------
def _read_bytes(f):
    f.seek(0)
    data = f.read()
    f.seek(0)
    return data


def load_image(data):
    try:
        Image.open(io.BytesIO(data)).verify()
        img = Image.open(io.BytesIO(data))
    except Exception:
        return None, "Le fichier n'est pas une image lisible."
    if (img.format or '').upper() not in ALLOWED_FORMATS:
        return None, 'Format non accepté : utilisez une photo JPG, PNG ou WEBP.'
    img = ImageOps.exif_transpose(img)
    if img.width < MIN_WIDTH or img.height < MIN_HEIGHT:
        return None, 'Image trop petite ou trop floue : reprenez la photo de plus près.'
    return img, None


def _ocr(img, angle=0):
    import pytesseract

    cmd = getattr(settings, 'TESSERACT_CMD', None)
    if cmd:
        pytesseract.pytesseract.tesseract_cmd = cmd

    work = img.convert('L')
    if angle:
        work = work.rotate(angle, expand=True)
    ratio = 1800 / float(work.width)
    work = work.resize((1800, max(1, int(work.height * ratio))))
    work = ImageOps.autocontrast(work)
    return pytesseract.image_to_string(work, lang='ara+fra+eng', config='--psm 6')


def read_text(img, keyword_sets):
    """OCR ; réessaie avec des rotations tant qu'aucun mot-clé n'est reconnu."""
    best_text, best_score = '', -1
    for angle in (0, 90, 270, 180):
        text = _ocr(img, angle)
        score = sum(count_keywords(text, kws) for kws in keyword_sets)
        if score > best_score:
            best_text, best_score = text, score
        if score >= 1:
            break
    return best_text


# ---------------------------------------------------------------------------
#  Point d'entrée
# ---------------------------------------------------------------------------
def check_document(file, kind, name_groups):
    """
    kind : 'cin_front' | 'cin_back' | 'permis'
    name_groups : [[prénom FR, prénom AR], [nom FR, nom AR]] (voir find_name_problems)
    Retourne un message d'erreur (str) ou None si le document est valide.
    Lève IdentityUnavailable si l'OCR est requis mais inutilisable.
    """
    if getattr(file, 'size', 0) > MAX_FILE_BYTES:
        return 'Fichier trop volumineux (8 Mo maximum).'

    img, err = load_image(_read_bytes(file))
    if err:
        return err

    required = getattr(settings, 'IDENTITY_OCR_REQUIRED', True)
    try:
        import pytesseract  # noqa: F401
    except ImportError:
        if required:
            raise IdentityUnavailable(
                "La vérification des documents est momentanément indisponible. Réessayez plus tard."
            )
        return None

    try:
        if kind == 'cin_front':
            text = read_text(img, [CIN_KEYWORDS, PERMIS_KEYWORDS])
            cin, permis = count_keywords(text, CIN_KEYWORDS), count_keywords(text, PERMIS_KEYWORDS)
            if cin == 0 or permis > cin:
                return "Cette photo n'est pas le recto d'une carte d'identité nationale (CIN)."
            joined = re.sub(r'(?<=\d)[\s.\-](?=\d)', '', text)
            if not re.search(r'(?<!\d)\d{8}(?!\d)', joined):
                return 'Numéro de CIN illisible : reprenez la photo bien nette, sans reflet.'
            if find_name_problems(text, name_groups):
                return 'Le nom lu sur la CIN ne correspond pas à celui de votre compte.'

        elif kind == 'cin_back':
            text = read_text(img, [CIN_BACK_KEYWORDS, PERMIS_KEYWORDS])
            back = count_keywords(text, CIN_BACK_KEYWORDS)
            arabic = len(re.findall(r'[\u0600-\u06FF]', text))
            if back == 0 and (count_keywords(text, PERMIS_KEYWORDS) > 0 or arabic < 15):
                return "Cette photo n'est pas le verso d'une carte d'identité nationale."

        elif kind == 'permis':
            text = read_text(img, [PERMIS_KEYWORDS, CIN_KEYWORDS])
            permis, cin = count_keywords(text, PERMIS_KEYWORDS), count_keywords(text, CIN_KEYWORDS)
            if permis == 0 or cin > permis:
                return "Cette photo n'est pas un permis de conduire."
            if find_name_problems(text, name_groups):
                return 'Le nom lu sur le permis ne correspond pas à celui de votre compte.'
    except IdentityUnavailable:
        raise
    except Exception:
        if required:
            raise IdentityUnavailable(
                "La lecture du document a échoué sur le serveur. Réessayez plus tard."
            )
        return None
    return None