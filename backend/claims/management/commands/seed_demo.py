from datetime import date, timedelta
from decimal import Decimal

from django.core.management.base import BaseCommand
from django.utils import timezone

from accounts.models import User
from claims.models import Appointment, Claim, Damage
from contracts.models import Contract
from vehicles.models import Vehicle

DEMO = '[DEMO] '

EXPERTS = [
    ('Karim', 'Ben Salah', 'karim.expert@assurance.tn', '20111222'),
    ('Salma', 'Trabelsi', 'salma.expert@assurance.tn', '20333444'),
]

# prénom, nom, email, téléphone, marque, modèle, immatriculation, année
INSURED = [
    ('Sami', 'Gharbi', 'sami.gharbi@demo.tn', '22111001', 'Peugeot', '208', '145 TUN 2101', 2020),
    ('Mouna', 'Jlassi', 'mouna.jlassi@demo.tn', '22111002', 'Renault', 'Clio', '158 TUN 7788', 2019),
    ('Walid', 'Mansour', 'walid.mansour@demo.tn', '22111003', 'Volkswagen', 'Golf', '172 TUN 3345', 2021),
    ('Rim', 'Chaabane', 'rim.chaabane@demo.tn', '22111004', 'Kia', 'Picanto', '190 TUN 9012', 2022),
]

# dommage : (pièce, type, gravité, confiance, coût min, coût max, statut, modifié par l'expert, source)
CLAIMS = [
    dict(who=0, status='attente_expertise', expert=0, days=3, collision='Choc arrière',
         address='Avenue Habib Bourguiba, Tunis', lat='36.800000', lon='10.180000',
         desc="Collision à un feu rouge, le véhicule tiers m'a percuté par l'arrière.",
         third=('Ahmed Ben Ali', '210 TUN 4410', 'STAR'),
         damages=[('Pare-chocs arrière', 'bosse', 'moyenne', 0.91, 300, 550, 'a_valider', False),
                  ('Feu arrière droit', 'phare', 'grave', 0.87, 150, 280, 'a_valider', False)]),
    dict(who=1, status='expertise', expert=0, days=5, collision='Choc latéral',
         address='Rue de Marseille, Tunis', lat='36.797000', lon='10.176000',
         desc="Bosse et rayure sur la portière lors d'un stationnement.",
         third=('', '', ''),
         damages=[('Portière avant gauche', 'bosse', 'moyenne', 0.88, 400, 700, 'confirme', False),
                  ('Aile avant gauche', 'rayure', 'legere', 0.79, 120, 220, 'a_valider', False)]),
    dict(who=2, status='declare', expert=None, days=0, collision='Choc avant',
         address='Autoroute A1, Ben Arous', lat='36.753000', lon='10.231000',
         desc="Collision en chaîne sur l'autoroute.",
         third=('Hatem Zouari', '185 TUN 1203', 'COMAR'),
         damages=[('Pare-chocs avant', 'fissure', 'grave', 0.93, 500, 900, 'a_valider', False),
                  ('Capot', 'bosse', 'grave', 0.85, 600, 1100, 'a_valider', False),
                  ('Phare avant droit', 'phare', 'grave', 0.90, 200, 350, 'a_valider', False)]),
    dict(who=3, status='recu', expert=None, days=1, collision='Bris de glace',
         address='La Marsa', lat='36.878000', lon='10.325000',
         desc='Pare-brise fissuré par une projection de gravier.',
         third=('', '', ''),
         damages=[('Pare-brise', 'vitre', 'moyenne', 0.90, 350, 600, 'a_valider', False)]),
    dict(who=0, status='attente_expertise', expert=1, days=2, collision='Choc latéral',
         address='Avenue de la Corniche, Sousse', lat='35.825000', lon='10.637000',
         desc="Rayure sur la portière arrière après une manoeuvre de parking.",
         third=('Mehdi Karray', '203 TUN 5521', 'GAT'),
         damages=[('Portière arrière droite', 'rayure', 'legere', 0.76, 100, 200, 'a_valider', False)]),
    dict(who=1, status='expertise', expert=1, days=6, collision='Choc avant',
         address='Ariana Ville', lat='36.866000', lon='10.165000',
         desc="Choc frontal à faible vitesse contre un poteau.",
         third=('', '', ''),
         damages=[('Pare-chocs avant', 'bosse', 'moyenne', 0.90, 300, 500, 'confirme', False),
                  ('Phare avant gauche', 'phare', 'moyenne', 0.82, 150, 260, 'confirme', True),
                  ('Aile avant droite', 'rayure', 'legere', 0.55, 80, 150, 'rejete', True)]),
    dict(who=2, status='validation', expert=0, days=12, collision='Choc arrière', processed=4,
         address='Nabeul centre', lat='36.451000', lon='10.735000',
         desc="Tamponnement à l'arrêt par un autre véhicule.",
         third=('Slim Dridi', '176 TUN 8890', 'Lloyd'), final='1450.00',
         notes="Dégâts cohérents avec le choc décrit. Remplacement du pare-chocs et du coffre.",
         damages=[('Pare-chocs arrière', 'bosse', 'grave', 0.94, 500, 800, 'confirme', False),
                  ('Coffre', 'bosse', 'moyenne', 1.00, 250, 400, 'confirme', True, 'expert'),
                  ('Feu arrière gauche', 'phare', 'moyenne', 0.84, 150, 250, 'confirme', False)]),
    dict(who=3, status='indemnisation', expert=1, days=25, collision='Choc latéral', processed=6,
         address='Route de Tunis, Sfax', lat='34.740000', lon='10.760000',
         desc="Choc latéral lors d'un croisement.",
         third=('Anis Hamdi', '165 TUN 6402', 'STAR'), final='980.00',
         notes='Dossier validé, indemnisation transmise.',
         damages=[('Portière avant droite', 'bosse', 'moyenne', 0.89, 350, 600, 'confirme', False),
                  ('Rétroviseur droit', 'fissure', 'legere', 0.72, 80, 150, 'confirme', True)]),
]


def make_user(email, first, last, phone, role, password):
    user = User.objects.filter(email=email).first()
    if not user:
        user = User.objects.create_user(
            email=email, password=password, first_name=first, last_name=last,
            phone=phone, role=role, is_verified=True)
    return user


class Command(BaseCommand):
    help = 'Crée des données de démonstration (experts, assurés, véhicules, contrats, sinistres)'

    def add_arguments(self, parser):
        parser.add_argument('--reset', action='store_true',
                            help='Supprime les sinistres de démo avant de les recréer')

    def handle(self, *args, **options):
        if options['reset']:
            Claim.objects.filter(description__startswith=DEMO).delete()
        elif Claim.objects.filter(description__startswith=DEMO).exists():
            self.stdout.write('Données de démo déjà présentes (utilisez --reset pour recréer).')
            return

        experts = [make_user(e, f, l, p, 'expert', 'Expert1234') for f, l, e, p in EXPERTS]

        insured, vehicles, contracts = [], [], []
        for i, (f, l, email, phone, brand, model, plate, year) in enumerate(INSURED, start=1):
            user = make_user(email, f, l, phone, 'assure', 'Demo1234')
            vehicle, _ = Vehicle.objects.get_or_create(
                plate_number=plate,
                defaults=dict(owner=user, brand=brand, model=model, year=year))
            # le premier contrat arrive à échéance dans 20 jours (alerte d'expiration)
            end = date.today() + timedelta(days=20 if i == 1 else 165)
            contract, _ = Contract.objects.get_or_create(
                number=f'CTR-2026-{i:04d}',
                defaults=dict(
                    holder=user, vehicle=vehicle, formula='tous_risques',
                    guarantees='Responsabilité civile, bris de glace, vol, incendie, dommages collision',
                    premium=Decimal('650.00') + 50 * i,
                    start_date=end - timedelta(days=365), end_date=end))
            insured.append(user)
            vehicles.append(vehicle)
            contracts.append(contract)

        now = timezone.now()
        for n, c in enumerate(CLAIMS):
            created = now - timedelta(days=c['days'], hours=n)
            claim = Claim.objects.create(
                insured=insured[c['who']], vehicle=vehicles[c['who']],
                contract=contracts[c['who']],
                expert=experts[c['expert']] if c['expert'] is not None else None,
                status=c['status'],
                accident_date=created - timedelta(hours=3),
                collision_type=c['collision'], description=DEMO + c['desc'],
                vehicles_involved=2 if c['third'][0] else 1,
                latitude=Decimal(c['lat']), longitude=Decimal(c['lon']), address=c['address'],
                third_party_name=c['third'][0], third_party_plate=c['third'][1],
                third_party_insurer=c['third'][2],
                expert_notes=c.get('notes', ''),
                final_amount=Decimal(c['final']) if c.get('final') else None)
            # created_at est automatique : on le remplace pour étaler les dates (statistiques)
            Claim.objects.filter(pk=claim.pk).update(
                created_at=created,
                processed_at=created + timedelta(days=c['processed']) if c.get('processed') else None)

            for d in c['damages']:
                Damage.objects.create(
                    claim=claim, part=d[0], damage_type=d[1], severity=d[2],
                    confidence=d[3], cost_min=d[4], cost_max=d[5],
                    status=d[6], modified_by_expert=d[7],
                    source=d[8] if len(d) > 8 else 'ia')

            if c['status'] in ('attente_expertise', 'expertise') and c['expert'] is not None:
                Appointment.objects.create(
                    claim=claim, expert=experts[c['expert']],
                    scheduled_at=now + timedelta(days=n + 1, hours=2),
                    location="Centre d'expertise, Tunis",
                    status='confirme' if c['status'] == 'expertise' else 'propose')

        self.stdout.write(self.style.SUCCESS(
            f'Démo créée : {len(experts)} experts, {len(insured)} assurés, '
            f'{len(CLAIMS)} sinistres.'))
        self.stdout.write('Experts : karim.expert@assurance.tn / salma.expert@assurance.tn  (mot de passe : Expert1234)')
        self.stdout.write('Assurés : sami.gharbi@demo.tn, mouna.jlassi@demo.tn... (mot de passe : Demo1234)')