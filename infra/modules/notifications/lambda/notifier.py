"""Notificador de Tero (SRV-1, ADR-006).

Recibe eventos de EventBridge, arma un mensaje legible y lo publica en SNS:
- ECR Image Scan: vulnerabilidades CRITICAL o HIGH en una imagen publicada.
- ECS Task State Change: una tarea de un servicio se detuvo por error.
- CloudWatch Alarm State Change: una alarma del ambiente pasó a ALARM o volvió a OK.
"""

import json
import os
import unicodedata

import boto3

TOPIC_ARN = os.environ["TOPIC_ARN"]
ENVIRONMENT = os.environ["ENVIRONMENT"]
RUNBOOK_URL = os.environ.get("RUNBOOK_URL", "")

_sns = None


def _client():
    global _sns
    if _sns is None:
        _sns = boto3.client("sns")
    return _sns


def _log(message, **fields):
    print(json.dumps({"level": "info", "service": "notifier", "message": message, **fields}))


def _ascii(text):
    # El asunto de SNS solo admite ASCII y menos de 100 caracteres
    plain = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode("ascii")
    return " ".join(plain.split())[:99]


def ecr_scan(detail):
    counts = detail.get("finding-severity-counts", {})
    critical = counts.get("CRITICAL", 0)
    high = counts.get("HIGH", 0)
    if critical == 0 and high == 0:
        return None
    repo = detail.get("repository-name", "?")
    tags = ", ".join(detail.get("image-tags", [])) or detail.get("image-digest", "?")
    subject = f"Vulnerabilidades en {repo}: {critical} CRITICAL, {high} HIGH"
    lines = [
        f"El escaneo de ECR encontró vulnerabilidades en {repo}.",
        f"Imagen: {tags}",
        f"Conteo por severidad: {json.dumps(counts, sort_keys=True)}",
        "",
        "Qué hacer:",
        f"1. Ver el detalle: aws ecr describe-image-scan-findings --repository-name {repo} --image-id imageDigest={detail.get('image-digest', '?')}",
        "2. Si hay parche, actualizar la dependencia o la imagen base y publicar un SHA nuevo.",
        "3. Si no hay parche, evaluar el riesgo y registrar la excepción en docs/dso-excepciones.md.",
    ]
    return subject, lines


def ecs_task(detail):
    service = detail.get("group", "?").removeprefix("service:")
    reason = detail.get("stoppedReason", "sin motivo")
    containers = [
        f"- {c.get('name')}: exit={c.get('exitCode', '-')} {c.get('reason', '')}".rstrip()
        for c in detail.get("containers", [])
    ]
    subject = f"Tarea de {service} detenida: {detail.get('stopCode', '?')}"
    lines = [
        f"Una tarea del servicio {service} se detuvo por error.",
        f"Código: {detail.get('stopCode', '?')}",
        f"Motivo: {reason}",
        f"Tarea: {detail.get('taskArn', '?')}",
        "Contenedores:",
        *(containers or ["- (sin datos)"]),
        "",
        "Qué hacer:",
        f"1. Ver los eventos del servicio: aws ecs describe-services --cluster tero-{ENVIRONMENT} --services {service} --query 'services[0].events[:5].message'",
        f"2. Ver los logs: aws logs tail /tero-{ENVIRONMENT}/{service} --since 15m",
        "3. Si la imagen no se puede bajar (CannotPullContainerError), revisar que el SHA de /tero/<env>/image_tag exista en ECR.",
    ]
    return subject, lines


def alarm(detail):
    name = detail.get("alarmName", "?")
    state = detail.get("state", {})
    previous = detail.get("previousState", {}).get("value", "?")
    value = state.get("value", "?")
    if value == "ALARM":
        subject = f"ALARMA {name}"
    else:
        subject = f"Resuelta {name} ({value})"
    lines = [
        f"La alarma {name} pasó de {previous} a {value}.",
        f"Motivo: {state.get('reason', 'sin motivo')}",
    ]
    if RUNBOOK_URL:
        lines += ["", f"Procedimiento de respuesta: {RUNBOOK_URL}/alertas.md"]
    return subject, lines


HANDLERS = {
    "ECR Image Scan": ecr_scan,
    "ECS Task State Change": ecs_task,
    "CloudWatch Alarm State Change": alarm,
}


def handler(event, context):
    kind = event.get("detail-type", "")
    build = HANDLERS.get(kind)
    result = build(event.get("detail", {})) if build else None
    if result is None:
        _log("ignored", detail_type=kind)
        return {"published": False}

    subject, lines = result
    subject = _ascii(f"[tero-{ENVIRONMENT}] {subject}")
    message = "\n".join(
        lines
        + [
            "",
            f"Ambiente: {ENVIRONMENT}  Región: {event.get('region', '?')}  Hora (UTC): {event.get('time', '?')}",
        ]
    )
    _client().publish(TopicArn=TOPIC_ARN, Subject=subject, Message=message)
    _log("published", detail_type=kind, subject=subject)
    return {"published": True, "subject": subject}
