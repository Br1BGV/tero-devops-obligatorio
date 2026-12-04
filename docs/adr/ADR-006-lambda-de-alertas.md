# ADR-006: Lambda de alertas de seguridad y operación

- **Estado:** Aceptado
- **Fecha:** 2026-12-04
- **Tarjetas:** SRV-1, SRV-2 (se integra con OBS-4)

## Contexto

La letra pide al menos un servicio serverless integrado con la arquitectura y con un propósito
claro, y valora que sea de seguridad u observabilidad. Además, el 04/12 tuvimos un incidente
real: las imágenes de dev quedaron rotas en ECR (ver CI-2b) y las tareas de ECS no podían
arrancar (`TaskFailedToStart`). Nadie se enteró hasta que el ALB respondió 503.

Hasta ahora, los eventos importantes existían en AWS pero nadie los miraba: el escaneo de ECR
registra vulnerabilidades, ECS registra por qué se detiene cada tarea y CloudWatch registra cuándo
se dispara una alarma.

## Decisión

Una **Lambda notificadora** por ambiente (`tero-<env>-notifier`, Python 3.12), disparada por
**EventBridge**, que publica un mensaje legible en un tópico **SNS** con suscripción por email:

| Evento | Por qué importa | Propósito |
|---|---|---|
| ECR Image Scan con CRITICAL o HIGH | Una imagen publicada tiene vulnerabilidades graves | Seguridad |
| ECS Task State Change: `STOPPED` con `TaskFailedToStart` o `EssentialContainerExited` en un servicio | Un servicio no arranca o se cae (habría avisado del incidente del 04/12) | Observabilidad |
| CloudWatch Alarm State Change de `tero-<env>-*` | Las alarmas de OBS-4 llegan con contexto y el link al runbook, no como JSON crudo | Observabilidad |

- Cada mensaje dice qué pasó, en qué ambiente y **qué hacer**: los comandos para diagnosticar y el
  link al procedimiento.
- Todo en Terraform, en un módulo reutilizable (`infra/modules/notifications`), instanciado en los
  tres ambientes.
- La regla de ECR se activa en un solo ambiente (`alert_on_ecr_findings = true` en dev), porque
  ECR es compartido y si no llegaría el mismo aviso tres veces.
- Rol de ejecución: `LabRole` (el Learner Lab no permite crear roles).

## Alternativas descartadas

- **Alarmas directas a SNS, sin Lambda:** funciona para las alarmas, pero el email es el JSON
  completo de CloudWatch y no cubre ECR ni ECS sin más piezas.
- **API Gateway** (la otra opción de la letra): la tienda no expone una API pública separada que
  justifique rate limiting o autenticación aparte; no resuelve un problema real de Tero.
- **Lambda de rotación de secretos:** la contraseña de RDS ya la rota AWS (ADR-004) y la del admin
  se rota por PR (SEC-3); una Lambda propia agregaría complejidad sin necesidad.
- **Slack o Teams en lugar de email:** el equipo no tiene un espacio de trabajo compartido; email
  no requiere credenciales extra.

## Consecuencias

- Costo prácticamente nulo: Lambda, SNS y EventBridge quedan dentro de la capa gratuita con este
  volumen.
- La suscripción por email hay que confirmarla una vez por ambiente.
- Si la Lambda falla, se pierde ese aviso: los errores quedan en `/aws/lambda/tero-<env>-notifier`.
  Mejora: una cola de mensajes fallidos (DLQ).
- El aviso de una tarea fallida llega por cada intento: si un servicio queda en un ciclo de
  reinicios, llegan varios mails. Es aceptable para el tamaño del equipo; la mejora sería agrupar
  por servicio.
- Demostración de punta a punta (SRV-2): `aws lambda invoke` con los eventos de ejemplo de
  `infra/modules/notifications/lambda/eventos/` y `aws cloudwatch set-alarm-state` sobre una
  alarma real. Ver `infra/README.md`.
