# ADR-007: Observabilidad con CloudWatch y métricas a partir de los logs

- **Estado:** Aceptado
- **Tarjetas:** OBS-1, OBS-2, OBS-3, OBS-4

## Contexto

La letra pide métricas de infraestructura o de aplicación, logs centralizados y estructurados, al
menos un dashboard y dos alertas con su procedimiento. Una de las observaciones del auditor era:
"algunos servicios ya exponen métricas, pero nadie hace la recolección ni las mira". En efecto,
`catalog`, `orders`, `cart` y `ui` exponen `/metrics` en formato Prometheus.

Restricciones del entorno:

- El Learner Lab no permite Cloud Map (ADR-005), que es lo que usaría un Prometheus para descubrir
  las tareas de ECS, cuyas IP cambian en cada despliegue.
- Cada tarea tiene 0,25 vCPU y 512 MB, y el presupuesto del lab es limitado.
- No queríamos cambiar el código de la aplicación.

## Decisión

Usar **Amazon CloudWatch** para todo, con lo que AWS ya trae y sin servidores propios:

- **Logs (OBS-1):** cada servicio escribe una línea JSON por request (`time`, `level`, `service`,
  `method`, `path`, `status`, `latency_ms`) y el driver `awslogs` la manda a
  `/tero-<env>/<servicio>`. Se consultan con Logs Insights, filtrando por campo.
- **Métricas de aplicación (OBS-2):** tres *metric filters* por servicio sobre esos logs generan
  `Requests`, `Errors` (status 400 o más) y `Latency`, en el namespace `Tero/tero-<env>`.
- **Métricas de infraestructura:** CPU y memoria de `AWS/ECS`, y el detalle por tarea, incluida la
  red, de Container Insights.
- **Dashboard y alarmas (OBS-3, OBS-4):** dashboard `tero-<env>` y tres alarmas (disponibilidad,
  errores 5xx y latencia p95), en Terraform (`infra/observability.tf`). Las alarmas no tienen
  acciones propias: avisan por mail a través de la Lambda de ADR-006.

Los endpoints `/metrics` **no se recolectan**. Las señales que pide la letra salen de los logs y
de las métricas de ECS y del ALB.

## Alternativas descartadas

- **Prometheus y Grafana propios en ECS:** es lo que sugiere `/metrics`, pero Prometheus necesita
  descubrir las tareas (sin Cloud Map habría que armarlo a mano), un disco para guardar las series
  y dos servicios más para mantener y pagar en cada ambiente.
- **Agente de CloudWatch como sidecar en cada tarea, leyendo `/metrics`:** recolecta lo que ya
  exponen los servicios, pero suma un contenedor por tarea (seis por ambiente) que compite por
  los 512 MB, más configuración por servicio. Es la mejora más directa si se quieren esas métricas.
- **Servicios administrados (Amazon Managed Prometheus y Managed Grafana):** agregan servicios,
  permisos y costos que no vimos en el curso y que no probamos en el lab.
- **Instrumentar el código con OpenTelemetry o métricas embebidas (EMF):** da métricas más finas,
  pero obliga a cambiar los seis servicios, en tres lenguajes.

## Consecuencias

- Logs, métricas, dashboard y alarmas están en un solo lugar, sin servidores que mantener, y
  cada ambiente tiene los suyos porque todo está en Terraform.
- Las métricas de aplicación dependen de los logs: si un servicio deja de loguear o cambia el
  formato, sus métricas desaparecen. `/health` y `/metrics` no se loguean, así que no cuentan.
- `Errors` incluye respuestas 4xx (por ejemplo, un 404). Para alertar se usa el 5xx del ALB.
- Los datos de `/metrics` (por ejemplo, métricas internas de Go o de Python) no se aprovechan.
  Mejora: el sidecar del agente de CloudWatch con su recolector de Prometheus.
- Costo: cada combinación de métrica y servicio es una métrica personalizada (18 por ambiente, unos
  USD 0,30 cada una por mes si está activa todo el mes) y cada alarma cuesta USD 0,10 por mes. Los
  logs se guardan 7 días.
