# Backlog del proyecto

39 tareas para cargar en el tablero Kanban. Los épicos siguen las secciones de la rúbrica,
de modo que el tablero sea trazable contra lo que se corrige.

*Columnas del tablero:* Backlog → To Do → In Progress → In Review → Done

*Etiquetas sugeridas:* una por épico (setup, git, sec, dock, test, dso, iac,
srv, obs, ci, doc), para poder filtrar y mostrar avance por área en la defensa.

> Capturar el estado del tablero en tres momentos: inicio, mitad y cierre. La primera
> captura se saca apenas estén cargadas las tarjetas, antes de mover ninguna.

---

## Restricciones de AWS Academy Learner Lab

Condicionan varias tareas, conviene tenerlas presentes antes de estimar:

| Restricción | Consecuencia para el proyecto |
|---|---|
| Credenciales temporales que rotan en cada sesión | Hay que refrescar los secrets de AWS en GitHub al empezar cada jornada. No se puede usar OIDC. |
| No se pueden crear roles ni políticas de IAM | Terraform debe *consumir* LabRole con un data source, nunca crearlo. |
| El laboratorio se apaga al cerrar la sesión | Los despliegues deben ser rápidos de recrear. Juega a favor en la defensa. |
| Presupuesto acotado (USD 50 del Learner Lab) | Evitar NAT Gateway y EKS. Fargate en subnets públicas. |
| Región restringida | Trabajar siempre en us-east-1. |

---

## Setup

| ID | Tarea | Criterio de terminado |
|---|---|---|
| SETUP-1 | Inscribir el equipo en Gestión y en la planilla de alumnos | Los 2 integrantes figuran inscriptos |
| SETUP-2 | Instalar el toolchain en las 2 máquinas: Docker, Go, Terraform, AWS CLI, GitHub CLI | docker compose up levanta Tero en las 2 |
| SETUP-3 | Verificar acceso al Learner Lab y documentar cómo obtener las credenciales | Procedimiento escrito, los 2 pudimos entrar |

## Git y colaboración

| ID | Tarea | Criterio de terminado |
|---|---|---|
| GIT-1 | Documentar y justificar la estrategia de ramificación | docs/estrategia-ramificacion.md ✅ |
| GIT-2 | Proteger main: sin push directo, 1 aprobación y checks de CI obligatorios | Configurado en Settings → Branches |
| GIT-3 | Dos PRs con revisión real entre integrantes, con capturas como evidencia | 2 PRs mergeados con comentarios |

## Secretos

| ID | Tarea | Criterio de terminado |
|---|---|---|
| SEC-1 | Sacar los secretos del repo: .env, .gitignore, .env.example y los defaults del admin | Nada arranca con credenciales por defecto ✅ |
| SEC-2 | Secretos en la nube: GitHub Secrets para AWS y Secrets Manager para la aplicación | Las tareas ECS reciben los secretos desde Secrets Manager (ADR-004) |
| SEC-3 | Runbook de rotación de credenciales | Documentado — *lo piden en la defensa* |

## Containerización

| ID | Tarea | Criterio de terminado |
|---|---|---|
| DOCK-1 | Dockerfiles multi-stage y no-root de los servicios Node: ui, admin, checkout | Imágenes funcionales, multi-stage, no-root, sobre alpine |
| DOCK-2 | Dockerfiles multi-stage y no-root de catalog, orders (Go) y cart (Python) | Imágenes funcionales, multi-stage, no-root, sobre base mínima |
| DOCK-3 | .dockerignore, lockfiles reproducibles y dejar de publicar los puertos de db y redis | Contexto sin node_modules ni .git, lockfile reproducible en ui y admin, Compose sin puertos de db ni redis |
| DOCK-4 | Comparativa de tamaño de imagen antes y después | Tabla en la documentación |

## Testing y calidad

| ID | Tarea | Criterio de terminado |
|---|---|---|
| TEST-1 | Pruebas funcionales del flujo catálogo → carrito → checkout → orden | Corren con Newman contra el stack |
| TEST-2 | Análisis estático en CI con umbrales que actúen como quality gate | El pipeline falla si no se cumplen |
| TEST-3 | Informe de interpretación de resultados | Párrafo con hallazgos y recomendaciones |

## DevSecOps

| ID | Tarea | Criterio de terminado |
|---|---|---|
| DSO-1 | Integrar Gitleaks, Trivy filesystem y Semgrep en el pipeline de CI | Secretos, dependencias y código analizados |
| DSO-2 | Escanear la imagen con Trivy antes del push y bloquear ante CRITICAL/HIGH sin parche | Imagen con CVE CRITICAL o HIGH sin parche no llega al registry |
| DSO-3 | Informe de hallazgos, remediaciones y excepciones justificadas | Documentado en docs/ |

## Infraestructura como código

| ID | Tarea | Criterio de terminado |
|---|---|---|
| IAC-1 | Base de Terraform: bucket S3 de estado remoto cifrado y LabRole vía data source | terraform apply corre en el Learner Lab y el estado no guarda secretos en claro |
| IAC-2 | Módulo de red: VPC, subnets públicas y security groups | Reutilizable entre ambientes |
| IAC-3 | Módulo de servicio ECS Fargate, más ECR y Application Load Balancer | Módulo reutilizado por los seis; ECR para las seis imágenes; ALB hacia ui y admin |
| IAC-4 | Datos: RDS PostgreSQL y Redis | Los servicios conectan; la elección de Redis queda registrada según el presupuesto |
| IAC-5 | .tfvars por ambiente (Dev, Test, Prod) y outputs documentados | Tres ambientes parametrizados y cada output tiene description |

## Serverless

| ID | Tarea | Criterio de terminado |
|---|---|---|
| SRV-1 | Lambda de notificación de alertas y hallazgos, desplegada con Terraform | Integrada con SNS y CloudWatch |
| SRV-2 | Demostrar una notificación end-to-end y registrar el propósito como ADR | Captura de la notificación recibida |

## Observabilidad

| ID | Tarea | Criterio de terminado |
|---|---|---|
| OBS-1 | Logs en JSON estructurado centralizados en CloudWatch Logs | Búsquedas y filtros funcionando |
| OBS-2 | Métricas de infraestructura y de aplicación de los seis servicios | CPU, memoria, latencia y errores visibles |
| OBS-3 | Dashboard de operación | Al menos un dashboard con métricas relevantes |
| OBS-4 | Dos alertas, cada una con su trigger y procedimiento de respuesta | Una de disponibilidad y otra de rendimiento o recursos, documentadas y probadas |

## CI/CD

| ID | Tarea | Criterio de terminado |
|---|---|---|
| CI-1 | Workflow de CI en cada PR: build, tests, calidad y seguridad | Corre sobre los seis servicios |
| CI-2 | Build y push de imágenes a ECR con tag inmutable | La versión en ejecución es identificable |
| CI-3 | Despliegue a Dev, Test y Prod con quality gates y aprobación manual en Test y Prod | Se promueve el mismo SHA, sin reconstruir |
| CI-4 | Runbook de rollback a la versión anterior | Probado — *lo piden en la defensa* |

## Documentación y entrega

| ID | Tarea | Criterio de terminado |
|---|---|---|
| DOC-1 | README completo con despliegue, variables y prerrequisitos | Alguien externo puede levantar el proyecto |
| DOC-2 | Diagramas de arquitectura, de pipeline CI/CD y de branching model | Los tres incluidos en la documentación |
| DOC-3 | ADRs, lecciones aprendidas y declaración de uso de IA generativa | Según exige la letra |
| DOC-4 | Capturas del tablero en los tres momentos | Inicio, mitad y cierre |
| DOC-5 | Armar el ZIP de entrega y ensayar la defensa | ZIP de menos de 40 MB subido antes del 07/12 a las 21:00; los 2 ensayamos |
