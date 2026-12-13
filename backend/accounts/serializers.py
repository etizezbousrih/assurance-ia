import hashlib
import re

from django.contrib.auth.password_validation import validate_password
from rest_framework import serializers
from rest_framework.exceptions import PermissionDenied
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer

from .identity import IdentityUnavailable, check_document
from .image_validation import (
    validate_cin_back,
    validate_cin_front,
    validate_permis,
    validate_profile_photo,
)
from .models import User


# =========================================================
# VALIDATION MOT DE PASSE
# =========================================================

def check_password_rules(value):
    """
    Règles :
    - Minimum 8 caractères
    - Une majuscule
    - Un chiffre
    - Respect des validateurs Django
    """
    if len(value) < 8:
        raise serializers.ValidationError(
            "Le mot de passe doit contenir au moins 8 caractères."
        )

    if not re.search(r'[A-Z]', value):
        raise serializers.ValidationError(
            "Le mot de passe doit contenir une majuscule."
        )

    if not re.search(r'\d', value):
        raise serializers.ValidationError(
            "Le mot de passe doit contenir un chiffre."
        )

    validate_password(value)
    return value


# =========================================================
# UTILITAIRES : COMPARAISON FICHIERS & DOCUMENTS D'IDENTITE
# =========================================================

# champ du modèle -> type de document pour le contrôle OCR
DOCUMENT_KINDS = {
    'cin_front': 'cin_front',
    'cin_back': 'cin_back',
    'permis_image': 'permis',
}

# champ du modèle -> validateur d'image existant (image_validation.py)
DOCUMENT_VALIDATORS = {
    'cin_front': validate_cin_front,
    'cin_back': validate_cin_back,
    'permis_image': validate_permis,
}


def file_digest(file):
    """
    Retourne le SHA256 d'un fichier sans laisser son curseur
    de lecture déplacé.
    """
    if not file:
        return None

    try:
        file.seek(0)
        digest = hashlib.sha256(file.read()).hexdigest()
        file.seek(0)
        return digest
    except (AttributeError, ValueError, OSError):
        return None


def _invoke_validator(validator_fn, image_file, user, first_name, last_name):
    """Appelle un validateur d'image en transmettant le contexte identité."""
    try:
        return validator_fn(
            image_file,
            user=user,
            first_name=first_name,
            last_name=last_name,
        )
    except TypeError:
        return validator_fn(image_file)


def _expected_name_parts(user, first_name, last_name):
    """Nom du compte (lettres latines) + nom en arabe s'il existe sur le modèle."""
    parts = [
        first_name,
        last_name,
        getattr(user, 'first_name_ar', '') if user else '',
        getattr(user, 'last_name_ar', '') if user else '',
    ]
    return [p for p in parts if p and str(p).strip()]


def _check_identity_document(file, field, user, first_name, last_name):
    """
    Contrôle OCR : le document est-il bien une CIN / un permis, et le nom
    correspond-il au compte ?  Lève ValidationError sinon.
    """
    try:
        message = check_document(
            file,
            DOCUMENT_KINDS[field],
            _expected_name_parts(user, first_name, last_name),
        )
    except IdentityUnavailable as exc:
        raise serializers.ValidationError(str(exc))
    if message:
        raise serializers.ValidationError(message)


# =========================================================
# INSCRIPTION ASSURE
# =========================================================

class RegisterSerializer(serializers.ModelSerializer):

    password = serializers.CharField(write_only=True)

    class Meta:
        model = User
        fields = [
            'id',
            'email',
            'phone',
            'first_name',
            'last_name',
            'password',
        ]
        extra_kwargs = {
            'first_name': {
                'required': True,
                'allow_blank': False,
            },
            'last_name': {
                'required': True,
                'allow_blank': False,
            },
            'phone': {
                'required': True,
                'allow_blank': False,
            },
        }

    def validate_password(self, value):
        return check_password_rules(value)

    def create(self, validated_data):
        return User.objects.create_user(**validated_data)


# =========================================================
# INSCRIPTION EXPERT
# =========================================================

class RegisterExpertSerializer(RegisterSerializer):

    class Meta(RegisterSerializer.Meta):
        fields = RegisterSerializer.Meta.fields + [
            'license_number',
        ]
        extra_kwargs = {
            **RegisterSerializer.Meta.extra_kwargs,
            'license_number': {
                'required': True,
                'allow_blank': False,
            },
        }

    def create(self, validated_data):
        return User.objects.create_user(
            role=User.Role.EXPERT,
            is_approved=False,
            **validated_data,
        )


# =========================================================
# PROFIL UTILISATEUR
# =========================================================

class UserSerializer(serializers.ModelSerializer):

    profile_complete = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = [
            'id',
            'email',
            'phone',
            'first_name',
            'last_name',
            'license_number',
            'role',
            'photo',
            'cin_front',
            'cin_back',
            'permis_image',
            'is_verified',
            'profile_complete',
        ]
        read_only_fields = [
            'id',
            'email',
            'role',
            'is_verified',
            'profile_complete',
        ]

    def get_profile_complete(self, obj):
        return bool(
            obj.first_name
            and obj.first_name.strip()
            and obj.last_name
            and obj.last_name.strip()
            and obj.phone
            and obj.phone.strip()
            and obj.photo
            and obj.cin_front
            and obj.cin_back
            and obj.permis_image
        )

    def validate(self, attrs):
        user = self.instance
        first_name = (
            attrs['first_name']
            if 'first_name' in attrs
            else getattr(user, 'first_name', '') or ''
        ).strip()
        last_name = (
            attrs['last_name']
            if 'last_name' in attrs
            else getattr(user, 'last_name', '') or ''
        ).strip()

        # Si le nom change, les documents déjà enregistrés doivent aussi
        # correspondre au nouveau nom : on les relit.
        name_changed = user is not None and (
            first_name != (user.first_name or '').strip()
            or last_name != (user.last_name or '').strip()
        )

        errors = {}

        if 'photo' in attrs and attrs['photo']:
            try:
                validate_profile_photo(attrs['photo'])
            except serializers.ValidationError as exc:
                errors['photo'] = exc.detail

        documents = {}  # champ -> fichier réellement présent après la mise à jour
        for field in DOCUMENT_KINDS:
            new_file = attrs.get(field)
            stored = getattr(user, field, None) if user else None
            documents[field] = new_file or (stored if stored else None)

            if new_file:
                target = new_file
            elif name_changed and stored:
                target = stored
            else:
                continue

            try:
                if new_file:
                    _invoke_validator(
                        DOCUMENT_VALIDATORS[field],
                        new_file,
                        user,
                        first_name,
                        last_name,
                    )
                if not first_name or not last_name:
                    raise serializers.ValidationError(
                        "Le prénom et le nom doivent être renseignés pour vérifier la CIN et le permis."
                    )
                _check_identity_document(target, field, user, first_name, last_name)
            except serializers.ValidationError as exc:
                errors[field] = exc.detail
            finally:
                if target is stored and stored:
                    try:
                        stored.close()
                    except Exception:
                        pass

        # Les trois documents doivent être différents les uns des autres.
        digests = {
            field: file_digest(f)
            for field, f in documents.items()
            if f and field not in errors
        }
        seen = {}
        for field, digest in digests.items():
            if not digest:
                continue
            if digest in seen:
                errors[field] = [
                    "Ce document est identique à un autre : envoyez la bonne photo pour chaque pièce."
                ]
            else:
                seen[digest] = field

        if errors:
            raise serializers.ValidationError(errors)

        return attrs

    def update(self, instance, validated_data):
        touched = name_changed = False
        old_names = ((instance.first_name or '').strip(), (instance.last_name or '').strip())

        instance = super().update(instance, validated_data)

        new_names = ((instance.first_name or '').strip(), (instance.last_name or '').strip())
        name_changed = new_names != old_names
        touched = name_changed or any(f in validated_data for f in DOCUMENT_KINDS)

        # Toutes les vérifications de validate() ont réussi : si les trois
        # documents sont présents, l'identité est vérifiée.
        if touched:
            all_present = all(getattr(instance, f) for f in DOCUMENT_KINDS)
            if instance.is_verified != all_present:
                instance.is_verified = all_present
                instance.save(update_fields=['is_verified'])

        return instance


# =========================================================
# CONNEXION
# =========================================================

class LoginSerializer(TokenObtainPairSerializer):

    def validate(self, attrs):
        data = super().validate(attrs)

        if (
            self.user.role == User.Role.EXPERT
            and not self.user.is_approved
        ):
            raise PermissionDenied(
                "Votre compte expert est en attente de validation "
                "par l'administrateur."
            )

        data['user'] = UserSerializer(
            self.user,
            context=self.context,
        ).data

        return data


# =========================================================
# MOT DE PASSE OUBLIE
# =========================================================

class ForgotPasswordSerializer(serializers.Serializer):

    email = serializers.EmailField()


# =========================================================
# REINITIALISATION MOT DE PASSE
# =========================================================

class ResetPasswordSerializer(serializers.Serializer):

    email = serializers.EmailField()

    code = serializers.CharField(
        min_length=6,
        max_length=6,
    )

    new_password = serializers.CharField(
        write_only=True,
    )

    def validate_new_password(self, value):
        return check_password_rules(value)