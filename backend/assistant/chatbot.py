"""
Assistant de l'assuré (US-23, US-24, US-25).

Il répond à partir des données réelles de la base, sans service externe :
  - US-23 : questions sur la procédure de sinistre ;
  - US-24 : état d'un dossier (le dernier, ou un numéro comme SIN-2026-0012) ;
  - US-25 : prix estimé des réparations.
Les fonctions « detect_intent » et « extract_claim_number » sont pures (testables
sans base de données).
"""
import re
import unicodedata

from django.db.models import Sum
from django.utils import timezone

# ---------------------------------------------------------------------------
#  Compréhension de la question
# ---------------------------------------------------------------------------
KEYWORDS = {
    'status': [
        'etat', 'statut', 'avancement', 'ou en est', 'suivi', 'mon dossier',
        'mon sinistre', 'sinistre n', 'traite', 'expert affecte',
        'حالة', 'ملف', 'وين وصل',
    ],
    'price': [
        'prix', 'cout', 'estim', 'combien', 'montant', 'tarif', 'devis',
        'reparation', 'indemnisation', 'rembours', 'facture',
        'سعر', 'تكلفة', 'كم', 'مبلغ',
    ],
    'contract': [
        'contrat', 'expire', 'expiration', 'echeance', 'renouvel',
        'validite', 'garantie', 'formule', 'عقد', 'انتهاء',
    ],
    'procedure': [
        'procedure', 'declarer', 'declaration', 'que faire', 'etape',
        'constat', 'document', 'delai', 'apres un accident', 'accident',
        'comment', 'rendez-vous', 'rendez vous', 'expertise', 'photo',
        'إجراءات', 'تصريح', 'حادث',
    ],
    'greeting': ['bonjour', 'bonsoir', 'salut', 'salam', 'hello', 'coucou', 'مرحبا', 'سلام', 'اهلا'],
    'thanks': ['merci', 'thanks', 'شكرا'],
    'help': ['aide', 'aider', 'que peux', 'que sais', 'help', 'مساعدة'],
}
PRIORITY = ['status', 'price', 'contract', 'procedure', 'help', 'thanks', 'greeting']
CLAIM_NUMBER = re.compile(r'sin[\s\-_]*(\d{4})[\s\-_]*(\d{3,5})')


def normalize(text):
    text = unicodedata.normalize('NFKD', text or '')
    text = ''.join(ch for ch in text if not unicodedata.combining(ch))
    text = text.lower().replace('’', "'")
    return re.sub(r'\s+', ' ', text).strip()


def extract_claim_number(text):
    """« état du dossier sin 2026 0012 » -> 'SIN-2026-0012'."""
    m = CLAIM_NUMBER.search(normalize(text))
    return f'SIN-{m.group(1)}-{m.group(2)}' if m else None


def detect_intent(text):
    norm = normalize(text)
    if not norm:
        return 'help'

    scores = {
        intent: sum(1 for kw in kws if kw in norm)
        for intent, kws in KEYWORDS.items()
    }
    # « SIN-2026-0012 » sans autre indication = demande d'état.
    if extract_claim_number(norm):
        scores['status'] += 1
        scores['procedure'] = 0  # « sin » ne doit pas déclencher la procédure

    best = max(PRIORITY, key=lambda i: (scores[i], -PRIORITY.index(i)))
    if scores[best] == 0:
        return 'unknown'
    # Le salut ne l'emporte jamais sur une vraie question.
    if best == 'greeting' and any(scores[i] for i in PRIORITY if i != 'greeting'):
        best = max((i for i in PRIORITY if i != 'greeting'), key=lambda i: scores[i])
    return best


# ---------------------------------------------------------------------------
#  Réponses
# ---------------------------------------------------------------------------
SUGGESTIONS = [
    'Comment déclarer un sinistre ?',
    'Où en est mon dossier ?',
    'Quel est le prix estimé ?',
    'Quand expire mon contrat ?',
]

PROCEDURE_TEXT = (
    "Voici la procédure après un accident :\n"
    "1. Mettez-vous en sécurité et, si besoin, appelez les secours.\n"
    "2. Remplissez le constat amiable avec l'autre conducteur (nom, immatriculation, assurance).\n"
    "3. Prenez des photos nettes des dégâts, sous plusieurs angles.\n"
    "4. Dans l'application : onglet « Sinistres » > « Déclarer », décrivez les faits et ajoutez les photos. "
    "L'IA analyse les dégâts.\n"
    "5. Un expert est affecté à votre dossier, puis il peut fixer un rendez-vous sur place.\n"
    "6. L'expert signe son rapport : vous pouvez le télécharger en PDF depuis le détail du dossier.\n\n"
    "Déclarez le plus vite possible : votre contrat fixe le délai maximum."
)
DOCUMENTS_TEXT = (
    "Pour déclarer un sinistre, préparez : le constat amiable (si un autre véhicule est impliqué), "
    "des photos des dégâts, la date, l'heure et le lieu de l'accident, et les informations du tiers "
    "(nom, immatriculation, assurance). Votre identité doit aussi être vérifiée (CIN et permis) dans votre profil."
)

STATUS_LABELS = {
    'recu': 'reçu, en attente d’affectation à un expert',
    'declare': 'déclaré, en attente d’affectation à un expert',
    'en_cours': 'en cours de traitement',
    'attente_expertise': 'en attente d’expertise',
    'expertise': 'en cours d’expertise',
    'validation': 'validé par l’expert',
    'indemnisation': 'en cours d’indemnisation',
    'traite': 'traité',
    'rejete': 'refusé',
}


def _money(value):
    try:
        return f"{float(value):,.0f}".replace(',', ' ') + ' DT'
    except (TypeError, ValueError):
        return '—'


def _claim_for(user, text):
    """Dossier visé : celui dont le numéro est cité, sinon le plus récent."""
    from claims.models import Claim

    qs = Claim.objects.filter(insured=user)
    number = extract_claim_number(text)
    if number:
        return qs.filter(number__iexact=number).first(), number
    return qs.order_by('-created_at').first(), None


def _status_label(claim):
    raw = (getattr(claim, 'status', '') or '').strip()
    if raw in STATUS_LABELS:
        return STATUS_LABELS[raw]
    display = getattr(claim, 'get_status_display', None)
    return (display() if display else raw).lower() or 'en cours'


def _status_reply(user, text):
    claim, asked = _claim_for(user, text)
    if claim is None:
        if asked:
            return f"Je ne trouve aucun dossier « {asked} » sur votre compte.", ['Où en est mon dossier ?']
        return (
            "Vous n'avez encore déclaré aucun sinistre. Pour en déclarer un : onglet « Sinistres » > « Déclarer ».",
            ['Comment déclarer un sinistre ?'],
        )

    lines = [f"Dossier {claim.number} : {_status_label(claim)}."]

    expert = getattr(claim, 'expert', None)
    if expert is not None:
        name = (expert.get_full_name() or expert.email or '').strip()
        lines.append(f"Expert affecté : {name}.")
    else:
        lines.append("Aucun expert n'est encore affecté : l'administration va s'en charger.")

    nxt = (
        claim.appointments.filter(scheduled_at__gte=timezone.now())
        .order_by('scheduled_at').first()
    )
    if nxt is not None:
        when = timezone.localtime(nxt.scheduled_at).strftime('%d/%m/%Y à %H:%M')
        place = getattr(nxt, 'location', '') or ''
        lines.append(f"Prochain rendez-vous d'expertise : {when}" + (f" ({place})." if place else '.'))

    if getattr(claim, 'signed_at', None):
        lines.append("Le rapport d'expertise est signé : vous pouvez le télécharger en PDF dans le détail du dossier.")
    final_amount = getattr(claim, 'final_amount', None)
    if final_amount not in (None, ''):
        lines.append(f"Montant final retenu : {_money(final_amount)}.")

    return '\n'.join(lines), [f'Prix estimé du dossier {claim.number}', 'Comment déclarer un sinistre ?']


def _price_reply(user, text):
    claim, asked = _claim_for(user, text)
    if claim is None:
        if asked:
            return f"Je ne trouve aucun dossier « {asked} » sur votre compte.", ['Où en est mon dossier ?']
        return (
            "Je n'ai pas encore de dossier à estimer. Déclarez un sinistre avec des photos "
            "(onglet « Sinistres ») : l'IA calcule alors une estimation des réparations.",
            ['Comment déclarer un sinistre ?'],
        )

    final_amount = getattr(claim, 'final_amount', None)
    damages = claim.damages.exclude(status='rejete')
    totals = damages.aggregate(lo=Sum('cost_min'), hi=Sum('cost_max'))
    lo, hi = totals['lo'] or 0, totals['hi'] or 0

    lines = []
    if final_amount not in (None, ''):
        lines.append(f"Dossier {claim.number} : l'expert a retenu un montant final de {_money(final_amount)}.")
    if hi:
        count = damages.count()
        lines.append(
            f"Estimation des réparations ({count} dommage{'s' if count > 1 else ''} retenu{'s' if count > 1 else ''}) : "
            f"entre {_money(lo)} et {_money(hi)}."
        )
    if not lines:
        lines.append(
            f"Le dossier {claim.number} n'a pas encore d'estimation chiffrée : "
            "elle apparaît quand l'IA et l'expert ont analysé les dégâts."
        )
    else:
        lines.append("Cette estimation est indicative : seul le montant final fixé par l'expert fait foi.")
    return '\n'.join(lines), [f'Où en est le dossier {claim.number} ?', 'Comment déclarer un sinistre ?']


def _contract_reply(user):
    from contracts.models import Contract

    contract = Contract.objects.filter(holder=user).order_by('-end_date', '-id').first()
    if contract is None:
        return "Je ne trouve aucun contrat sur votre compte.", []
    end = getattr(contract, 'end_date', None)
    end = end.date() if hasattr(end, 'date') else end
    if not end:
        return f"Votre contrat {contract.number} n'a pas de date de fin renseignée.", []

    days = (end - timezone.localdate()).days
    when = end.strftime('%d/%m/%Y')
    if days < 0:
        text = f"Votre contrat {contract.number} a expiré le {when}. Contactez votre agence pour le renouveler."
    elif days == 0:
        text = f"Votre contrat {contract.number} expire aujourd'hui ({when})."
    else:
        text = f"Votre contrat {contract.number} expire le {when}, dans {days} jour{'s' if days > 1 else ''}."
    return text, ['Où en est mon dossier ?']


def answer(user, message):
    """Retourne {'reply': str, 'intent': str, 'suggestions': [str]}."""
    intent = detect_intent(message)
    suggestions = list(SUGGESTIONS)

    if intent == 'status':
        reply, suggestions = _status_reply(user, message)
    elif intent == 'price':
        reply, suggestions = _price_reply(user, message)
    elif intent == 'contract':
        reply, suggestions = _contract_reply(user)
    elif intent == 'procedure':
        norm = normalize(message)
        reply = DOCUMENTS_TEXT if ('document' in norm or 'papier' in norm) else PROCEDURE_TEXT
        suggestions = ['Où en est mon dossier ?', 'Quel est le prix estimé ?']
    elif intent == 'greeting':
        name = (getattr(user, 'first_name', '') or '').strip()
        reply = f"Bonjour{' ' + name if name else ''} ! Je suis l'assistant de votre assurance. Comment puis-je vous aider ?"
    elif intent == 'thanks':
        reply = "Avec plaisir ! N'hésitez pas si vous avez d'autres questions."
    elif intent == 'help':
        reply = (
            "Je peux vous aider à :\n"
            "• comprendre la procédure en cas de sinistre ;\n"
            "• suivre l'état de votre dossier ;\n"
            "• connaître le prix estimé des réparations ;\n"
            "• vérifier la date d'expiration de votre contrat."
        )
    else:
        reply = (
            "Je n'ai pas compris votre question. Je peux répondre sur la procédure de sinistre, "
            "l'état de votre dossier, le prix estimé ou votre contrat."
        )

    return {'reply': reply, 'intent': intent, 'suggestions': suggestions}