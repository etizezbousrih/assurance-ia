import io

from django.http import HttpResponse
from django.shortcuts import get_object_or_404
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.lib.units import cm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle
from rest_framework import permissions
from rest_framework.views import APIView

from .models import Claim
from .views import _is_admin_user


def _money(value):
    try:
        return f"{float(value):,.0f}".replace(',', ' ') + ' DT'
    except (TypeError, ValueError):
        return '-'


def _full_name(user):
    if user is None:
        return '-'
    name = ''
    if hasattr(user, 'get_full_name'):
        name = (user.get_full_name() or '').strip()
    return name or getattr(user, 'email', '') or getattr(user, 'username', '') or '-'


def _label(obj, field):
    getter = getattr(obj, f'get_{field}_display', None)
    return getter() if getter else str(getattr(obj, field, '') or '-')


def build_expertise_pdf(claim):
    buffer = io.BytesIO()
    doc = SimpleDocTemplate(
        buffer, pagesize=A4,
        leftMargin=2 * cm, rightMargin=2 * cm, topMargin=2 * cm, bottomMargin=2 * cm,
        title=f'Rapport d\'expertise {claim.number}',
    )
    styles = getSampleStyleSheet()
    h1, h2, normal = styles['Title'], styles['Heading2'], styles['BodyText']
    story = []

    story.append(Paragraph("Rapport d'expertise", h1))
    story.append(Paragraph(f"Sinistre n° {claim.number}", normal))
    story.append(Spacer(1, 12))

    vehicle = claim.vehicle
    vehicle_txt = f"{getattr(vehicle, 'brand', '')} {getattr(vehicle, 'model', '')}".strip() or '-'
    info = [
        ['Assuré', _full_name(claim.insured)],
        ['Véhicule', vehicle_txt],
        ['Immatriculation', getattr(vehicle, 'plate_number', '-') or '-'],
        ['Expert', _full_name(claim.expert)],
        ['Date de l\'accident', claim.accident_date.strftime('%d/%m/%Y %H:%M') if claim.accident_date else '-'],
        ['Lieu', getattr(claim, 'address', '') or '-'],
    ]
    t = Table(info, colWidths=[4.5 * cm, 12.5 * cm])
    t.setStyle(TableStyle([
        ('FONTNAME', (0, 0), (0, -1), 'Helvetica-Bold'),
        ('GRID', (0, 0), (-1, -1), 0.4, colors.lightgrey),
        ('BACKGROUND', (0, 0), (0, -1), colors.whitesmoke),
        ('VALIGN', (0, 0), (-1, -1), 'TOP'),
    ]))
    story.append(t)

    story.append(Paragraph('Dommages retenus', h2))
    rows = [['Pièce', 'Type', 'Gravité', 'Coût estimé']]
    total_min = total_max = 0
    for d in claim.damages.exclude(status='rejete'):
        cmin = float(getattr(d, 'cost_min', 0) or 0)
        cmax = float(getattr(d, 'cost_max', 0) or 0)
        total_min += cmin
        total_max += cmax
        rows.append([
            d.part,
            _label(d, 'damage_type'),
            _label(d, 'severity'),
            f"{_money(cmin)} - {_money(cmax)}",
        ])
    if len(rows) == 1:
        rows.append(['Aucun dommage retenu', '', '', ''])
    else:
        rows.append(['Total estimé', '', '', f"{_money(total_min)} - {_money(total_max)}"])

    dt = Table(rows, colWidths=[5 * cm, 3.5 * cm, 3 * cm, 5.5 * cm], repeatRows=1)
    dt.setStyle(TableStyle([
        ('BACKGROUND', (0, 0), (-1, 0), colors.HexColor('#1D4ED8')),
        ('TEXTCOLOR', (0, 0), (-1, 0), colors.white),
        ('FONTNAME', (0, 0), (-1, 0), 'Helvetica-Bold'),
        ('GRID', (0, 0), (-1, -1), 0.4, colors.lightgrey),
        ('FONTNAME', (0, -1), (-1, -1), 'Helvetica-Bold'),
    ]))
    story.append(dt)

    story.append(Paragraph('Décision de l\'expert', h2))
    story.append(Paragraph(f"<b>Montant final retenu :</b> {_money(claim.final_amount)}", normal))
    notes = (getattr(claim, 'expert_notes', '') or '').strip()
    if notes:
        story.append(Spacer(1, 8))
        story.append(Paragraph('<b>Observations :</b>', normal))
        story.append(Paragraph(notes.replace('\n', '<br/>'), normal))

    doc.build(story)
    return buffer.getvalue()


class ClaimExpertiseReportPdfView(APIView):
    """GET /api/claims/<pk>/expertise-report/pdf/"""

    permission_classes = [permissions.IsAuthenticated]

    def perform_content_negotiation(self, request, force=False):
        # Réponse PDF : on ignore l'en-tête Accept pour éviter l'erreur 406.
        renderer = self.get_renderers()[0]
        return renderer, renderer.media_type

    def get(self, request, pk):
        claim = get_object_or_404(
            Claim.objects.select_related('insured', 'vehicle', 'expert')
            .prefetch_related('damages'),
            pk=pk,
        )
        user = request.user
        allowed = (
            claim.insured_id == user.id
            or claim.expert_id == user.id
            or _is_admin_user(user)
        )
        if not allowed:
            return HttpResponse('Accès refusé.', status=403)

        pdf = build_expertise_pdf(claim)
        response = HttpResponse(pdf, content_type='application/pdf')
        response['Content-Disposition'] = f'inline; filename="rapport_expertise_{claim.number}.pdf"'
        return response