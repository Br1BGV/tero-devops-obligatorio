# Tero: despliegue en AWS con prácticas DevOps

Tero es una tienda en línea hecha con seis microservicios: tienda (`ui`), catálogo, carrito, checkout, órdenes y panel de administración, más PostgreSQL y Redis. Este repositorio tiene la aplicación y todo lo que la lleva a AWS de forma repetible:

- **Infraestructura como código** con Terraform: red, ECS Fargate, ALB, RDS, ElastiCache, ECR, observabilidad y una Lambda de alertas, con tres ambientes (`dev`, `test` y `prod`).
- **CI/CD** con GitHub Actions: build, pruebas, calidad, seguridad, publicación en ECR y despliegue con quality gates entre ambientes.
- **Operación:** logs estructurados, métricas, dashboard, alarmas con aviso por mail y runbooks.

> Los nombres técnicos (servicios `catalog`, `carts`, `orders`, `checkout`, variables `RETAIL_*`, usuario de base de datos `retail_user`) se mantienen tal como los dejó el equipo de desarrollo original.

## Contenido

1. [Arquitectura](#arquitectura)
2. [Estructura del repositorio](#estructura-del-repositorio)
3. [Prerrequisitos](#prerrequisitos)
4. [Ejecutar en local](#ejecutar-en-local)
5. [Desplegar en AWS paso a paso](#desplegar-en-aws-paso-a-paso)
6. [Variables y configuración](#variables-y-configuración)
7. [Pipeline de CI/CD](#pipeline-de-cicd)
8. [Seguridad, calidad y observabilidad](#seguridad-calidad-y-observabilidad)
9. [Operación diaria](#operación-diaria)
10. [Documentación](#documentación)

## Arquitectura

Cada ambiente es una copia completa de esta arquitectura, con su propia VPC y su propio estado de Terraform. Los diagramas completos (arquitectura, pipeline y ramas) están en [docs/diagramas.md](docs/diagramas.md).

- **Entrada:** un ALB público. El puerto 80 va a la tienda (`ui`) y el 8081 al panel (`admin`).
- **Servicios:** seis servicios en ECS Fargate, uno por microservicio, con su imagen en ECR etiquetada con el SHA del commit.
- **Comunicación interna:** un ALB interno con un puerto por servicio (catalog 9001, carts 9002, checkout 9003, orders 9004). Reemplaza el descubrimiento de servicios, que el Learner Lab no permite (ADR-005).
- **Datos:** RDS PostgreSQL 16 y ElastiCache Redis 7 en subnets privadas. Las credenciales están en Secrets Manager (ADR-004).
- **Red:** las tareas corren en subnets públicas con IP pública, sin NAT Gateway (ADR-003). Solo aceptan tráfico de los ALB.
- **Observabilidad:** logs JSON en CloudWatch Logs, métricas de infraestructura y de aplicación, un dashboard y tres alarmas.
- **Alertas:** EventBridge dispara una Lambda que avisa por mail (SNS) cuando una alarma cambia de estado, cuando una tarea falla o cuando ECR encuentra vulnerabilidades (ADR-006).

| Origen | Destino | Descripción |
| --- | --- | --- |
| UI | Catalog, Cart, Checkout, Orders | La tienda llama a cada servicio por HTTP |
| Checkout | Orders | Crea la orden al confirmar la compra |
| Checkout | Redis | Guarda el checkout en curso |
| Catalog, Cart, Orders | PostgreSQL | Bases `catalogdb`, `cartdb` y `orders` |
| Admin | PostgreSQL | Lee y modifica productos y órdenes |

| Servicio | Lenguaje / framework | Imagen final | Persistencia |
| --- | --- | --- | --- |
| `ui` | TypeScript / Express | `node:22-alpine`, usuario no-root | — |
| `admin` | TypeScript / Express | `node:22-alpine`, usuario no-root | PostgreSQL |
| `checkout` | TypeScript / NestJS | `node:22-alpine`, usuario no-root | Redis |
| `catalog` | Go 1.26 / Gin + GORM | `distroless/static-debian12:nonroot` | PostgreSQL |
| `orders` | Go 1.26 / Gin + GORM | `distroless/static-debian12:nonroot` | PostgreSQL |
| `cart` (servicio `carts`) | Python 3.12 / FastAPI | `python:3.12-slim`, usuario no-root | PostgreSQL |

Todas las imágenes son multi-stage y tienen `.dockerignore`.

## Estructura del repositorio

```
.
├── .github/workflows/
│   ├── ci.yml              # CI/CD: build, pruebas, calidad, seguridad, publicación y despliegue
│   ├── deploy.yml          # Despliegue reutilizable de un ambiente (lo llama ci.yml)
│   ├── terraform.yml       # Validación, plan y apply de la infraestructura
│   └── security-ci.yml     # Gitleaks, Trivy fs y Semgrep en PRs que tocan código o infra
├── src/                    # Los seis microservicios, cada uno con su Dockerfile
├── infra/                  # Terraform: raíz por ambiente, módulos y repositorios de ECR
│   ├── envs/               # .tfvars y backend por ambiente (sin secretos)
│   ├── modules/            # network, data, ecs-service, notifications
│   ├── shared/             # Repositorios de ECR, compartidos por los tres ambientes
│   └── bootstrap/          # Script del bucket del estado (lo único fuera de Terraform)
├── scripts/                # lab-login.sh (credenciales) y db-init.sh (bases iniciales)
├── tests/newman/           # Pruebas funcionales del flujo de compra
├── docs/                   # Diagramas, ADRs, runbooks, informes y lecciones aprendidas
├── docker-compose.yml      # Ejecución local
└── init-db.sql             # Bases iniciales para la ejecución local
```

## Prerrequisitos

**Para ejecutar en local:**

- [Docker](https://docs.docker.com/get-docker/) 24+ y Docker Compose v2.20+.
- Node.js 22 (solo para correr las pruebas con Newman).

**Para desplegar en AWS:**

- Cuenta de **AWS Academy Learner Lab** (usa el rol `LabRole`, que ya existe; el lab no permite crear roles de IAM).
- [AWS CLI v2](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html).
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 o más nuevo (el pipeline usa 1.17.2).
- [GitHub CLI](https://cli.github.com/) (`gh`), con sesión iniciada, para cargar las credenciales del lab en los secrets del repositorio.
- Permisos de administrador en el repositorio de GitHub, para configurar secrets, Environments y la protección de `main`.

## Ejecutar en local

El `.env` no se versiona: cada integrante crea el suyo a partir de la plantilla.

```bash
cp .env.example .env
# completar POSTGRES_PASSWORD, ADMIN_USERNAME, ADMIN_PASSWORD y ADMIN_JWT_SECRET
docker compose up --build
```

Si falta alguna variable obligatoria, `docker compose` se detiene y dice cuál.

| Servicio | URL |
| --- | --- |
| Tienda | http://localhost:8080 |
| Admin | http://localhost:8081 (usuario y contraseña del `.env`) |

Pruebas funcionales contra el stack local:

```bash
npx --yes newman@6 run tests/newman/flujo-compra.postman_collection.json
```

Comandos útiles:

```bash
docker compose down              # detener
docker compose down -v           # detener y borrar los datos
docker compose up --build <svc>  # reconstruir un servicio
docker compose logs -f <svc>     # ver los logs de un servicio
```

## Desplegar en AWS paso a paso

Hay dos momentos: la **preparación**, que se hace una sola vez por cuenta, y el **despliegue normal**, que hace el pipeline en cada merge a `main`.

### 1. Credenciales del Learner Lab (en cada sesión)

Las credenciales del lab vencen en 4 horas como máximo. Se usan en la máquina de trabajo y en GitHub Actions.

1. En AWS Academy: **Start Lab** y esperar el indicador verde.
2. **AWS Details → AWS CLI: Show** y copiar el bloque completo, con `[default]`.
3. Correr el script y pegar el bloque (cerrar con `Ctrl+D`):

```bash
./scripts/lab-login.sh --github
```

El script guarda las credenciales en `~/.aws/credentials`, verifica la cuenta y actualiza los secrets `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` y `AWS_SESSION_TOKEN` del repositorio. Detalle en [docs/runbooks/credenciales-learner-lab.md](docs/runbooks/credenciales-learner-lab.md).

### 2. Preparación (una sola vez)

**2.1. Bucket del estado de Terraform.** Es el único recurso que no crea Terraform:

```bash
./infra/bootstrap/create-state-bucket.sh
```

Crea `tero-tfstate-<ID de cuenta>` con versionado, cifrado y acceso público bloqueado. Si la cuenta es otra, actualizar `bucket` en `infra/envs/*.backend.hcl`.

**2.2. GitHub.** En **Settings** del repositorio:

- **Branches:** proteger `main` con PR obligatorio, 1 aprobación de alguien distinto al autor y los checks de CI obligatorios ([docs/estrategia-ramificacion.md](docs/estrategia-ramificacion.md)).
- **Environments:** crear `dev` (sin revisor), `test` y `prod`, estos dos con revisor obligatorio.
- **Secrets:** los cargan `lab-login.sh --github` (paso 1).

**2.3. Mail de alertas.** Poner el correo que recibe los avisos en `alert_email` de cada `infra/envs/<ambiente>.tfvars`. Después del primer apply, AWS manda un mail para confirmar la suscripción: hasta que se confirma, no llega ningún aviso.

**2.4. Repositorios de ECR.** Los crea el workflow **Terraform** (stack `shared`) al integrar a `main`, o a mano con **Actions → Terraform → Run workflow** sobre `main`.

**2.5. Versión inicial de cada ambiente.** El SHA desplegado vive en SSM. Se crea una sola vez, con un SHA cuyas imágenes ya estén en ECR (por ejemplo, después del primer CI en `main`):

```bash
aws ssm put-parameter --name /tero/dev/image_tag --type String --value <SHA de 40 caracteres>
```

**2.6. Primer despliegue de un ambiente.** Con el parámetro creado, correr **Actions → Terraform → Run workflow** (o mergear algo a `main`). Cuando termine el apply, crear las bases iniciales (RDS crea solo `orders`):

```bash
./scripts/db-init.sh dev
```

El script lanza una tarea de ECS dentro de la VPC que crea `catalogdb`, `cartdb` y la tabla `cart_items`, y reinicia `catalog` y `carts`. Es idempotente.

**2.7. Verificar.**

```bash
cd infra
terraform init -input=false -reconfigure -backend-config=envs/dev.backend.hcl
ALB_URL="$(terraform output -raw alb_url)"
curl -fsS "$ALB_URL/health"
npx --yes newman@6 run ../tests/newman/flujo-compra.postman_collection.json --env-var baseUrl="$ALB_URL"
```

La tienda queda en `alb_url` y el panel en el mismo host, puerto 8081.

### 3. Despliegue normal (cada cambio)

1. Rama `feature/<tarea>` desde `main`, cambios y PR.
2. En el PR corren CI (build, pruebas, calidad, seguridad) y, si cambia `infra/`, el plan de Terraform. Otro integrante revisa y aprueba.
3. Al mergear a `main`, el pipeline publica las imágenes con el SHA del commit, despliega **dev** y corre Newman contra la tienda.
4. Si Newman pasa, el run queda esperando aprobación para **test**. Con la aprobación, despliega test con el mismo SHA y vuelve a correr Newman contra esa tienda. Si pasa, espera aprobación para **prod** y lo despliega igual.

Las credenciales del lab tienen que estar vigentes antes de mergear (paso 1). Si un apply falla, no se usa *Re-run*: el plan guardado queda viejo. Se corrige y se corre de nuevo.

### 4. Test y Prod

Usan los mismos módulos con sus `.tfvars` ([infra/envs/](infra/envs)): VPC propia, prod con 2 tareas por servicio, instancias más grandes y backup de 7 días. Para el primer despliegue de cada uno se repiten los pasos 2.5 y 2.6 con `test` o `prod`. Para destruir un ambiente:

```bash
cd infra
terraform init -reconfigure -backend-config=envs/test.backend.hcl
terraform destroy -var-file=envs/test.tfvars \
  -var image_tag="$(aws ssm get-parameter --name /tero/test/image_tag --query Parameter.Value --output text)"
```

### 5. Apagar y encender (ahorro de costo)

Dev encendido cuesta unos USD 4,5 a 5 por día. Cuando no se usa, se bajan las tareas a 0; la base y Redis quedan:

```bash
for s in ui admin catalog carts checkout orders; do
  aws ecs update-service --cluster tero-dev --service "$s" --desired-count 0 --query 'service.serviceName' --output text
done
```

Para volver, el mismo comando con `1`, después de confirmar que RDS está `available`. Un merge a `main` o un apply también las vuelve a poner en 1. Al bajarlas llega un mail de la alarma `tero-dev-ui-sin-hosts-sanos`: es lo esperado.

## Variables y configuración

### Terraform (por ambiente, en `infra/envs/<ambiente>.tfvars`)

Los `.tfvars` se versionan porque no tienen secretos.

| Variable | Descripción | dev | test | prod |
| --- | --- | --- | --- | --- |
| `environment` | Nombre del ambiente | `dev` | `test` | `prod` |
| `vpc_cidr` | Rango de la VPC | `10.10.0.0/16` | `10.20.0.0/16` | `10.30.0.0/16` |
| `public_subnets` / `private_subnets` | Zona → CIDR de cada subnet | 2 + 2 | 2 + 2 | 2 + 2 |
| `db_instance_class` | Tamaño de RDS | `db.t3.micro` | `db.t3.micro` | `db.t3.small` |
| `db_backup_retention_days` | Días de backup de RDS | 1 | 1 | 7 |
| `redis_node_type` | Tamaño de Redis | `cache.t3.micro` | `cache.t3.micro` | `cache.t3.small` |
| `service_desired_count` | Tareas por servicio | 1 | 1 | 2 |
| `admin_secret_version` | Subirla en uno rota las credenciales del admin | 1 | 1 | 1 |
| `alert_email` | Correo que recibe las alertas | — | — | — |
| `alert_on_ecr_findings` | Avisar hallazgos de ECR (solo en un ambiente, ECR es compartido) | `true` | `false` | `false` |
| `image_tag` | SHA desplegado. No va en el `.tfvars`: se lee de SSM | SSM | SSM | SSM |

`project` (`tero`) y `aws_region` (`us-east-1`) tienen valor por defecto. Todas las variables tienen descripción y validación en [infra/variables.tf](infra/variables.tf). El detalle de cada recurso está en [infra/README.md](infra/README.md).

### Fuera de Terraform

| Dónde | Qué | Quién lo escribe |
| --- | --- | --- |
| SSM `/tero/<env>/image_tag` | SHA desplegado en el ambiente | El pipeline después de cada deploy; a mano solo para un rollback |
| Secrets Manager, secreto de RDS | Usuario y contraseña de PostgreSQL | RDS (`manage_master_user_password`), con rotación cada 7 días |
| Secrets Manager `tero-<env>/admin` | Usuario, contraseña y clave JWT del admin | Terraform (`random_password`) |
| GitHub Secrets `AWS_*` | Credenciales del lab para los workflows | `scripts/lab-login.sh --github` |

Ningún secreto está en el código ni en el repositorio.

### Variables de entorno de la aplicación

En AWS las define Terraform en cada task definition ([infra/ecs.tf](infra/ecs.tf)); las marcadas con 🔒 se inyectan desde Secrets Manager y no aparecen en texto plano. En local salen de `docker-compose.yml` y del `.env`.

| Servicio | Variables |
| --- | --- |
| ui | `RETAIL_UI_ENDPOINTS_CATALOG`, `_CARTS`, `_CHECKOUT`, `_ORDERS`: URL de cada servicio (en AWS, el ALB interno con su puerto) |
| catalog | `RETAIL_CATALOG_PERSISTENCE_PROVIDER` (`postgres`), `_ENDPOINT` (host:puerto), `_DB_NAME` (`catalogdb`), 🔒 `_USER`, 🔒 `_PASSWORD` |
| orders | `RETAIL_ORDERS_PERSISTENCE_ENDPOINT`, `_NAME` (`orders`), 🔒 `_USERNAME`, 🔒 `_PASSWORD` |
| carts | `CART_PERSISTENCE_PROVIDER` (`postgres`), `CART_POSTGRES_HOST`, `_PORT`, `_DB` (`cartdb`), 🔒 `CART_POSTGRES_USER`, 🔒 `CART_POSTGRES_PASSWORD` |
| checkout | `RETAIL_CHECKOUT_PERSISTENCE_PROVIDER` (`redis`), `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL`, `RETAIL_CHECKOUT_ENDPOINTS_ORDERS` |
| admin | `DB_HOST`, `DB_PORT`, 🔒 `DB_USER`, 🔒 `DB_PASSWORD`, 🔒 `ADMIN_USERNAME`, 🔒 `ADMIN_PASSWORD`, 🔒 `ADMIN_JWT_SECRET` |

En local, `.env` tiene que definir `POSTGRES_PASSWORD`, `ADMIN_USERNAME`, `ADMIN_PASSWORD` y `ADMIN_JWT_SECRET`; no tienen valor por defecto.

## Pipeline de CI/CD

Definido como código en [.github/workflows](.github/workflows). El diagrama completo está en [docs/diagramas.md](docs/diagramas.md#2-pipeline-de-cicd).

| Etapa | Herramienta | Corta el pipeline si… |
| --- | --- | --- |
| Build | `docker build` de cada servicio | la imagen no construye |
| Pruebas | Tests de cada servicio (`node --test`, `go test`, `unittest`) | falla un test |
| Calidad y SAST | Semgrep (`p/ci` y `p/security-audit`) | aparece al menos un hallazgo |
| Secretos | Gitleaks | detecta una credencial |
| Dependencias (SCA) | Trivy filesystem | hay un CVE HIGH o CRITICAL en las dependencias |
| Imagen | Trivy image, antes de publicar | hay un CVE HIGH o CRITICAL con parche disponible |
| Publicación | ECR, tag = SHA del commit, inmutable | — |
| Deploy dev | Terraform + `services-stable` + verificación de la versión | el apply falla o algún servicio no queda en el SHA |
| Quality gate dev | Newman contra la tienda desplegada | falla el flujo de compra: no se promueve |
| Deploy test | Mismo SHA, aprobación manual en el Environment `test` | un revisor no aprueba |
| Quality gate test | Newman contra la tienda de test | falla el flujo de compra: Prod no se ofrece |
| Deploy prod | Mismo SHA, aprobación manual en el Environment `prod` | un revisor no aprueba |

Las etapas de build a imagen corren en cada PR; publicación y despliegue, solo al integrar a `main`. La infraestructura tiene su propio workflow ([terraform.yml](.github/workflows/terraform.yml)): `fmt`, `validate` y `plan` en cada PR que toca `infra/`, y `apply` al integrar.

La estrategia de ramas es **GitHub Flow** (`main` + `feature/*` + PR con revisión), justificada en [docs/estrategia-ramificacion.md](docs/estrategia-ramificacion.md).

## Seguridad, calidad y observabilidad

- **Hallazgos de seguridad:** informe, remediaciones y excepciones justificadas en [docs/dso-informe-hallazgos.md](docs/dso-informe-hallazgos.md) y [docs/dso-excepciones.md](docs/dso-excepciones.md).
- **Calidad y pruebas:** Semgrep con umbral de 0 hallazgos; Newman recorre catálogo → carrito → checkout → orden y un checkout inexistente (404).
- **Interpretación de las pruebas:** Newman pasó 6 requests y 6 assertions sin fallas, tanto en local como contra cada ambiente desplegado. El producto del catálogo llega al carrito, el checkout suma envío e impuestos y `orders` devuelve la orden. El hallazgo principal es que la suite es corta: los tests de CI cubren la salud o una función puntual de cada servicio, y el flujo no prueba un carrito vacío, un submit sin checkout previo ni una caída de `orders`. La siguiente mejora es agregar esos casos negativos y medir cobertura en los servicios con más lógica (checkout y cart).
- **Observabilidad:**
  - logs JSON de los seis servicios en CloudWatch Logs (`/tero-<env>/<servicio>`), consultables con Logs Insights;
  - métricas de aplicación (`Tero/tero-<env>`: Requests, Errors, Latency) y de infraestructura (CPU, memoria y red);
  - dashboard `tero-<env>` (`terraform output -raw dashboard_url`);
  - alarmas de disponibilidad, errores y rendimiento, con su procedimiento en [docs/runbooks/alertas.md](docs/runbooks/alertas.md).

## Operación diaria

| Situación | Runbook |
| --- | --- |
| Renovar las credenciales del lab | [credenciales-learner-lab.md](docs/runbooks/credenciales-learner-lab.md) |
| Volver a la versión anterior | [rollback.md](docs/runbooks/rollback.md) |
| Rotar la contraseña de la base o del admin | [rotacion-credenciales.md](docs/runbooks/rotacion-credenciales.md) |
| Llegó un mail de alerta | [alertas.md](docs/runbooks/alertas.md) |

## Documentación

- Diagramas (arquitectura, pipeline de CI/CD, modelo de ramas): [docs/diagramas.md](docs/diagramas.md)
- Decisiones de diseño (ADR): [docs/adr](docs/adr/README.md)
- Infraestructura en detalle: [infra/README.md](infra/README.md)
- Estrategia de ramificación: [docs/estrategia-ramificacion.md](docs/estrategia-ramificacion.md)
- Lecciones aprendidas: [docs/lecciones-aprendidas.md](docs/lecciones-aprendidas.md)
- Uso de IA generativa: [docs/uso-de-ia.md](docs/uso-de-ia.md)
