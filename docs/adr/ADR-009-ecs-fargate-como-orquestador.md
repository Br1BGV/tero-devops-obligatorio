# ADR-009: ECS Fargate como orquestador

- **Estado:** Aceptado
- **Tarjetas:** IAC-3, IAC-8

## Contexto

La letra pide desplegar los contenedores en un servicio de orquestación en la nube (ECS, EKS o
equivalente). Tero son seis servicios chicos, sin estado propio: los datos están en RDS y Redis.
Lo van a operar personas sin experiencia en infraestructura, el presupuesto del Learner Lab es
limitado y el lab no deja crear roles de IAM.

## Decisión

**Amazon ECS con Fargate**, todo en Terraform:

- Un cluster por ambiente (`tero-<env>`) con Container Insights.
- Un servicio de ECS por microservicio, con el módulo reutilizable `modules/ecs-service`: task
  definition de 0,25 vCPU y 512 MB, logs a CloudWatch y secretos desde Secrets Manager.
- Health checks del ALB en `/health` y *circuit breaker* con rollback automático.
- Cantidad de tareas por ambiente con `service_desired_count`: 1 en dev y test, 2 en prod.
- `LabRole` como execution role y task role (ADR-002).

Es el servicio que se usó en el laboratorio de contenedores del curso.

## Alternativas descartadas

- **EKS (Kubernetes):** más flexible y portable, pero el control plane cobra por hora en cada
  cluster (unos USD 2,4 por día, sin contar nodos) y pide aprender y operar Kubernetes: manifiestos,
  ingress, nodos y permisos. Es demasiado para seis servicios y para un equipo que no lo va a mantener.
- **ECS sobre EC2:** más barato con carga constante, pero hay que elegir, parchear y escalar
  instancias. Con Fargate no hay servidores que mantener.
- **Docker Compose en una EC2:** es lo que ya tenía Tero, en otra máquina. No da health checks,
  reemplazo automático de tareas ni despliegues sin corte.
- **App Runner o Elastic Beanstalk:** más simples, pero con menos control sobre red, balanceo y
  despliegue, y no los vimos en el curso.

## Consecuencias

- No hay servidores que parchear ni capacidad que planificar: se paga por tarea encendida. Bajar
  las tareas a 0 deja el costo de cómputo en cero.
- Cada servicio se despliega, escala y falla por separado.
- Las tareas de Fargate necesitan salida a internet para bajar su imagen y mandar logs: en el lab
  salen por IP pública (ADR-003).
- Sin Cloud Map, los servicios se encuentran a través de un ALB interno (ADR-005).
- El escalado es manual (`service_desired_count`). Mejora: *auto scaling* por CPU o por cantidad
  de requests.
- Si en el futuro se quisiera Kubernetes, las imágenes y el pipeline sirven igual; cambia la
  infraestructura de despliegue.
