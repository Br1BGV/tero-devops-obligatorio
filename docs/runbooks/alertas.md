# Runbook: respuesta a alertas (OBS-4)

Cada alarma de un ambiente se llama `tero-<env>-*`. Cuando cambia de estado (a `ALARM` y de vuelta a `OK`), la regla `alarmas` de EventBridge dispara la Lambda `tero-<env>-notifier`, que manda un mail por el tópico `tero-<env>-alertas` con un link a este documento (SRV-1, ADR-006). Las alarmas no tienen `alarm_actions` propias.

El dashboard `tero-<env>` (OBS-3) muestra todo lo que se menciona acá: `terraform output -raw dashboard_url` desde `infra/`.

Los ejemplos usan `dev`. Para test o prod, cambiar `tero-dev` por `tero-test` o `tero-prod`.

## Primeros pasos, para cualquier alarma

1. Abrir el dashboard y mirar desde cuándo cambió la métrica.
2. Ver si hubo un despliegue en ese momento (Actions → CI, o el parámetro `/tero/dev/image_tag`).
3. Mirar los eventos de los servicios:

```bash
for s in ui admin catalog carts checkout orders; do
  echo "== $s"
  aws ecs describe-services --no-cli-pager --cluster tero-dev --services "$s" \
    --query 'services[0].[runningCount,desiredCount,events[0:3].message]' --output text
done
```

## Alarma 1: `tero-<env>-ui-sin-hosts-sanos`

**Qué significa:** el target group de la tienda (`ui`) no tiene ninguna tarea sana durante 2 minutos. Desde afuera, la tienda está caída: el ALB responde 503.

**Trigger:** `HealthyHostCount` mínimo menor a 1, dos períodos de 1 minuto seguidos. Sin datos también cuenta como alarma.

**Caso esperado:** al bajar las tareas a 0 para ahorrar (fuera de horario), esta alarma se dispara una vez y vuelve a `OK` al subirlas. No hay que hacer nada.

**Qué hacer si no fue a propósito:**

1. ¿La tarea corre? Si `runningCount` de `ui` es 0 con `desiredCount` 1, ver por qué se detuvo:

```bash
aws ecs list-tasks --cluster tero-dev --service-name ui --desired-status STOPPED --query 'taskArns[0]' --output text
aws ecs describe-tasks --cluster tero-dev --tasks <arn> --query 'tasks[0].[stoppedReason,containers[0].reason]' --output text
```

   - `CannotPullContainerError`: la imagen no está en ECR. Desplegar un SHA que exista (runbook de rollback, `docs/runbooks/rollback.md`).
   - `ResourceInitializationError` con secretos: revisar que el secreto exista en Secrets Manager y que las credenciales del lab no hayan vencido.

2. ¿La tarea corre pero no pasa el health check? Ver el log del contenedor en `/tero-dev/ui` (CloudWatch Logs Insights) y probar `/health`.
3. ¿Fue un despliegue? Si el circuit breaker ya volvió a la versión anterior, igual hay que alinear SSM y Terraform con ese SHA (rollback).
4. Si nada de lo anterior aplica, forzar un despliegue nuevo de la misma versión:

```bash
aws ecs update-service --no-cli-pager --cluster tero-dev --service ui --force-new-deployment --query 'service.serviceName'
```

**Cierre:** el mail de `OK` llega solo cuando vuelve a haber una tarea sana.

## Alarma 2: `tero-<env>-alb-5xx`

**Qué significa:** los servicios detrás del ALB público devolvieron más de 5 respuestas 5xx en 5 minutos. La tienda responde, pero algo falla adentro.

**Trigger:** suma de `HTTPCode_Target_5XX_Count` mayor a 5 en un período de 5 minutos. Sin tráfico no hay datos y no se dispara.

**Qué hacer:**

1. Buscar qué servicio y qué ruta fallan. Los logs son JSON (OBS-1); en Logs Insights, sobre los log groups `/tero-dev/*`:

```
fields @timestamp, service, method, path, status, latency_ms
| filter status >= 500
| stats count() by service, path
| sort count() desc
```

2. Según el servicio:
   - `ui` falla porque un servicio interno no responde: mirar el gráfico de errores por servicio del dashboard y los eventos de ECS de ese servicio.
   - Errores de base de datos en `catalog`, `carts` u `orders`: verificar que RDS esté `available` y que la contraseña no haya rotado (`docs/runbooks/rotacion-credenciales.md`).
   - Errores de Redis en `checkout`: verificar el cluster `tero-dev-redis`.
3. Si empezó con un despliegue, volver a la versión anterior (`docs/runbooks/rollback.md`).

**Cierre:** el mail de `OK` llega cuando pasan 5 minutos sin superar el umbral.

## Alarma 3: `tero-<env>-alb-latencia-p95`

**Qué significa:** la tienda responde, pero lenta. El 5 % de los requests más lentos tarda más de 1 segundo.

**Trigger:** p95 de `TargetResponseTime` del ALB público mayor a 1 segundo en un período de 5 minutos. Sin tráfico no se dispara.

**Qué hacer:**

1. En el dashboard, ver el gráfico de latencia p95 por servicio de la aplicación: muestra qué servicio está lento (`ui` llama a los demás, así que su latencia incluye la de ellos).
2. Ver CPU y memoria de ese servicio. Si está cerca del 100 %, la tarea (0,25 vCPU, 512 MB) se queda corta: escalar a 2 tareas mientras se investiga.

```bash
aws ecs update-service --no-cli-pager --cluster tero-dev --service <servicio> --desired-count 2 --query 'service.desiredCount'
```

3. Si CPU y memoria están bien, buscar las rutas lentas en Logs Insights:

```
fields @timestamp, service, path, latency_ms
| filter latency_ms > 1000
| stats count(), max(latency_ms) by service, path
```

   Una consulta lenta suele venir de la base: revisar las métricas de RDS (CPU y conexiones).
4. Si empezó con un despliegue, volver a la versión anterior (`docs/runbooks/rollback.md`).
5. Al terminar, volver `desiredCount` al valor del ambiente (dev y test 1, prod 2) o, mejor, correr el workflow de Terraform.

**Cierre:** el mail de `OK` llega cuando el p95 baja del umbral.

## Alertas de seguridad: hallazgos de ECR

No son alarmas de CloudWatch: la regla `ecr-hallazgos` (solo en dev, porque ECR es compartido) manda un mail cuando el escaneo de una imagen publicada encuentra vulnerabilidades HIGH o CRITICAL. Procedimiento: clasificar cada hallazgo (SO base o dependencia, con parche o sin parche) y remediarlo o registrar la excepción, como en `docs/dso-informe-hallazgos.md` y `docs/dso-excepciones.md`.

## Probar las alarmas sin romper nada (demo de SRV-2)

```bash
aws cloudwatch set-alarm-state --alarm-name tero-dev-alb-5xx \
  --state-value ALARM --state-reason "Prueba del flujo de alertas (SRV-2)"
```

Llega el mail de alarma. En el siguiente período de evaluación la alarma vuelve sola a `OK` y llega el mail de resolución.
