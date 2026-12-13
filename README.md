# Assurance Auto IA

Plateforme de gestion des sinistres automobiles assistée par intelligence artificielle.

| Rôle | Ce qu'il fait |
|---|---|
| **Assuré** (application mobile) | Crée son compte, complète son profil (CIN recto/verso, permis), ajoute ses véhicules, consulte ses contrats, déclare un sinistre avec photos analysées par l'IA, suit l'état de son dossier et reçoit le rendez-vous d'expertise. |
| **Expert** (portail web) | Reçoit les dossiers affectés, valide ou corrige les dommages détectés, planifie le rendez-vous, fixe le montant final et signe le rapport PDF. |
| **Administrateur** (portail web) | Approuve les experts, affecte les dossiers, gère les utilisateurs, les contrats et la table de tarification. |

## Architecture

```
Assurance/
├── backend/      Django REST Framework + PostgreSQL (API, JWT, OCR de la CIN, tarification)
├── web/          React + Vite (portails Expert et Administrateur)
├── mobile_app/   Flutter (application Assuré)
└── ai-service/   FastAPI + YOLOv8 (détection des dommages) — facultatif
```

Le prix d'une réparation vient toujours de la table de tarification (marque, modèle, pièce, gravité), jamais directement du modèle d'IA. Le montant final est décidé par l'expert.

## Installation

### Prérequis
Python 3.12, PostgreSQL, Node.js 20+, Flutter, [Tesseract OCR](https://github.com/UB-Mannheim/tesseract/wiki) (langues `fra`, `eng`, `ara`).

### 1. Backend

```powershell
cd backend
python -m venv venv
venv\Scripts\Activate.ps1
pip install -r requirements.txt
copy .env.example .env          # puis renseignez SECRET_KEY et DB_PASSWORD
python manage.py migrate
python manage.py import_prix    # charge la table de tarification
python manage.py seed_demo      # données de démonstration
python manage.py createsuperuser
python manage.py runserver 0.0.0.0:8000
```

Créez d'abord la base : `CREATE DATABASE assurance_db;`

### 2. Portail web

```powershell
cd web
npm install
npm run dev                     # http://localhost:5173
```

### 3. Application mobile

```powershell
cd mobile_app
flutter pub get
flutter run -d chrome
# Téléphone Android relié en USB :
adb reverse tcp:8000 tcp:8000
flutter run -d <id_du_téléphone> --dart-define=API_URL=http://127.0.0.1:8000
```

### 4. Service IA (facultatif)

Le modèle entraîné (`best.pt`) n'est pas dans le dépôt. Placez-le dans `ai-service/models/` puis :

```powershell
cd ai-service
python -m venv venv
venv\Scripts\Activate.ps1
pip install fastapi "uvicorn[standard]" ultralytics python-multipart pillow
uvicorn main:app --port 8001
```

## Comptes de démonstration

Créés par `python manage.py seed_demo` (réservés au développement) :

| Rôle | Email | Mot de passe |
|---|---|---|
| Expert | karim.expert@assurance.tn | Expert1234 |
| Expert | salma.expert@assurance.tn | Expert1234 |
| Assuré | sami.gharbi@demo.tn | Demo1234 |

L'administrateur se crée avec `createsuperuser` puis le rôle `admin`.

## Sécurité

- Authentification JWT (accès 30 min, renouvellement 7 jours avec rotation et liste noire).
- Connexion rapide par empreinte sur mobile : seul le jeton de renouvellement est stocké, dans le coffre sécurisé du téléphone. Le mot de passe n'est jamais enregistré.
- Contrôle des images de profil : visage détecté (photo) et lecture OCR (CIN, permis).
- Les fichiers `.env` et les documents envoyés par les utilisateurs (`media/`) ne sont jamais publiés.

## Technologies

Django 6 · Django REST Framework · SimpleJWT · PostgreSQL · React · Vite · Flutter · FastAPI · YOLOv8 · Tesseract · ReportLab
