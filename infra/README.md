# Infraestructura (Terraform)

Infraestructura de Tero en AWS definida con Terraform. Todo se crea desde este código, salvo el bucket del estado remoto.

## Estructura
infra/
├── bootstrap/create-state-bucket.sh # Crea el bucket S3 del estado (único recurso fuera de Terraform)
├── envs/
│ ├── {dev,test,prod}.backend.hcl # Backend por ambiente (un estado por ambiente)
│ └── {dev,test,prod}.tfvars # Valores por ambiente (sin secretos)
├── versions.tf # Versiones de Terraform y del provider; backend S3 parcial
├── providers.tf # Provider AWS y etiquetas por defecto
├── variables.tf # Variables con descripción y validación
├── main.tf # Data sources (cuenta, LabRole) y módulos
└── outputs.tf # Outputs documentados
## Prerrequisitos

- Terraform >= 1.10 (se usa `use_lockfile` para el bloqueo del estado)
- AWS CLI v2
- Credenciales vigentes del AWS Learner Lab (ver `docs/runbooks/credenciales-learner-lab.md`)

## Primer uso (una sola vez por cuenta)

```bash
./infra/bootstrap/create-state-bucket.sh
```

Crea `tero-tfstate-<ACCOUNT_ID>` con versionado, cifrado AES256 y acceso público bloqueado. Es idempotente. Si cambia la cuenta, actualizar `bucket` en `envs/*.backend.hcl`.

## Desplegar un ambiente

```bash
cd infra
ENV=dev   # dev | test | prod
terraform init -reconfigure -backend-config=envs/$ENV.backend.hcl
terraform plan  -var-file=envs/$ENV.tfvars
terraform apply -var-file=envs/$ENV.tfvars
```

`-reconfigure` es necesario al cambiar de ambiente para que Terraform apunte al estado correcto.

## Variables

| Variable | Descripción | Default |
|---|---|---|
| `project` | Prefijo de nombres de recursos | `tero` |
| `environment` | `dev`, `test` o `prod` (validado) | — (obligatoria) |
| `aws_region` | Región de AWS | `us-east-1` |
| `vpc_cidr` | Rango CIDR de la VPC del ambiente | — (obligatoria) |
| `public_subnets` | Mapa zona => CIDR para subnets públicas | — (obligatoria) |
| `private_subnets` | Mapa zona => CIDR para subnets privadas | — (obligatoria) |

## Decisiones

- **Estado remoto en S3, uno por ambiente:** aísla los ambientes; un `destroy` en dev no puede afectar prod.
- **Bloqueo con `use_lockfile`:** evita applies simultáneos sin necesitar DynamoDB.
- **Estado cifrado (SSE-S3) y bucket privado:** el estado puede contener datos sensibles.
- **`LabRole` por data source:** el Learner Lab no permite crear roles de IAM.
- **Sin secretos en `.tfvars`:** por eso se versionan. Las credenciales nunca van al repo.

## Destruir un ambiente

```bash
terraform destroy -var-file=envs/$ENV.tfvars
```

El bucket del estado no se destruye con Terraform; se borra a mano al cerrar el proyecto.

## Repositorios de imágenes (`infra/shared`)

Raíz de Terraform aparte, con su propio estado (`tero/shared/terraform.tfstate`, backend en `envs/shared.backend.hcl`). Crea un repositorio de ECR por servicio: `tero/{ui,admin,catalog,carts,checkout,orders}`.

**Por qué una raíz aparte:** los repositorios son **compartidos por los tres ambientes** (la imagen se construye una vez y se promueve Dev → Test → Prod sin reconstruir). Si estuvieran en `infra/`, cada ambiente intentaría crear los mismos repositorios y el segundo apply fallaría con `RepositoryAlreadyExistsException`.

Lo aplica el pipeline (`.github/workflows/terraform.yml`, stack `shared`) al mergear a `main`. A mano, solo para pruebas:

```bash
cd infra/shared
terraform init -backend-config=../envs/shared.backend.hcl
terraform plan
```

| Variable | Descripción | Default |
|---|---|---|
| `project` | Prefijo de los repositorios | `tero` |
| `aws_region` | Región de AWS | `us-east-1` |
| `services` | Servicios con repositorio propio | los seis de Tero |
| `images_to_keep` | Imágenes que conserva cada repositorio | `10` |

| Output | Uso |
|---|---|
| `registry` | `docker login` en CI: `aws ecr get-login-password \| docker login --username AWS --password-stdin <registry>` |
| `repository_urls` | Mapa servicio => URL para `docker tag` y `docker push` |

**Decisiones:**

- **Tags inmutables (`IMMUTABLE`)**: el tag es el SHA del commit y nunca se reemplaza, así la imagen probada en Dev es exactamente la que llega a Prod. No se usa `latest`. El workflow `.github/workflows/ci.yml` publica ese tag al integrar a `main`, después de los gates de CI y de escanear con Trivy la imagen que se sube.
- **`scan_on_push`**: escaneo básico de vulnerabilidades en ECR para cada imagen publicada. Complementa a Trivy, que corta el pipeline antes de publicar. El `docker build` del job Publicar usa `--provenance=false`: si la imagen lleva la attestation de Buildx, ECR recibe un índice OCI y no la escanea.
- **Cifrado AES256** (claves administradas por AWS), igual que el bucket del estado.
- **Ciclo de vida**: las imágenes sin tag se borran al día, y se conservan las últimas `images_to_keep` por repositorio, para controlar el costo de almacenamiento.
- **`force_delete = true`** (riesgo aceptado, entorno de laboratorio): permite destruir los repositorios aunque tengan imágenes. En producción real iría en `false`.
- **Riesgo conocido**: la política de ciclo de vida cuenta pushes, no qué está desplegado. Si Prod corre una imagen y después hay más de `images_to_keep` pushes de ese servicio, esa imagen se borra y un reinicio de la tarea fallaría. Mejora posible: que el pipeline de promoción agregue un tag `prod-<SHA>` excluido de la limpieza.

## Datos: RDS PostgreSQL y Redis (`modules/data`)

Módulo que usa cada ambiente desde `infra/main.tf`. Crea, en las subnets privadas:

- **RDS PostgreSQL 16** (`<prefijo>-postgres`): base inicial `orders`, usuario `retail_user`, disco gp3 cifrado. La contraseña la genera y la guarda RDS en Secrets Manager (`manage_master_user_password`, ADR-004); Terraform solo conoce el ARN del secreto (output `db_master_secret_arn`).
- **ElastiCache Redis 7.1** (`<prefijo>-redis`): un nodo, usado por checkout (output `redis_url`).

Las bases `catalogdb` y `cartdb` y la tabla `cart_items` se crean en IAC-8 (tarea de ECS con `psql`), porque RDS solo crea una base y no es accesible desde fuera de la VPC.

| Variable | dev | test | prod |
|---|---|---|---|
| `db_instance_class` | `db.t3.micro` | `db.t3.micro` | `db.t3.small` |
| `db_backup_retention_days` | 1 | 1 | 7 |
| `redis_node_type` | `cache.t3.micro` | `cache.t3.micro` | `cache.t3.small` |

**Riesgos aceptados:**

- **PostgreSQL sin SSL (`rds.force_ssl = 0`)**: catalog y orders tienen `sslmode=disable` fijo en el código, y admin usa `pg` sin SSL. RDS con PostgreSQL 16 exige SSL por defecto, así que se desactiva en el parameter group. El tráfico no sale de la VPC: va entre subnets privadas y `rds-sg` solo acepta a las tareas de ECS. Mejora: que la aplicación tome `sslmode` de una variable de entorno y volver a `rds.force_ssl = 1`.
- **Redis sin AUTH ni TLS** (ADR-004) y **sin cifrado en reposo**: con un solo nodo (`aws_elasticache_cluster`) ElastiCache no lo ofrece. Solo guarda compras en curso; los pedidos quedan en PostgreSQL.
- **Sin Multi-AZ, sin snapshot final y sin protección contra borrado**: permite destruir los ambientes del laboratorio. En producción real irían Multi-AZ, `deletion_protection` y snapshot final.

**Costo:** RDS `db.t3.micro` y Redis `cache.t3.micro` suman alrededor de USD 0,04 por hora por ambiente, mientras estén encendidos. Test y prod se levantan solo para las pruebas y la evidencia, y después se destruyen.

## Servicios: ECS Fargate y ALB (IAC-3)

Por ambiente, en la raíz `infra/` (`ecs.tf`, `alb.tf`, `secrets.tf`, `db-init.tf`):

- **Cluster** `tero-<env>` con Container Insights.
- **Logs (OBS-1):** cada request sale a stdout como una línea JSON (`time`, `level`, `service`, `method`, `path`, `status`, `latency_ms`). El driver `awslogs` las junta en CloudWatch, un grupo por servicio: `/tero-<env>/{ui,admin,catalog,carts,checkout,orders}`. `/health` y `/metrics` no se loguean. En Logs Insights, con esos grupos seleccionados:

  ```
  fields @timestamp, service, method, path, status, latency_ms
  | filter status >= 400
  | sort @timestamp desc
  | limit 50
  ```

  `filter service = "catalog"` acota a un servicio. `filter path = "/catalog/products"` acota a una ruta.
- **Métricas (OBS-2).** La letra pide CPU y memoria, o latencia y errores. El backlog pide las dos cosas, para los seis servicios.
  - Infraestructura: CloudWatch, namespace `AWS/ECS`, dimensiones `ClusterName = tero-<env>` y `ServiceName` (`ui`, `admin`, `catalog`, `carts`, `checkout`, `orders`). `CPUUtilization` y `MemoryUtilization`. Container Insights del cluster publica el detalle en `ECS/ContainerInsights` (`CpuUtilized`, `MemoryUtilized`).
  - Aplicación: cada línea de request de esos logs genera métricas en el namespace `Tero/tero-<env>`, dimensión `Service`. `Requests` (cantidad), `Errors` (status 400 o más) y `Latency` (milisegundos de `latency_ms`). `/health` y `/metrics` no entran, porque no se loguean. Aparecen recién después del apply, y solo con tráfico nuevo.

  ```bash
  aws cloudwatch list-metrics --namespace Tero/tero-dev
  ```
- **Dashboard y alarmas (OBS-3, OBS-4)** en `observability.tf`. Dashboard `tero-<env>`: CPU, memoria y red por servicio, requests, 5xx, latencia y hosts sanos del ALB público, y las métricas de aplicación de OBS-2 (`terraform output -raw dashboard_url`). Alarmas `tero-<env>-ui-sin-hosts-sanos` (disponibilidad: HealthyHostCount de ui < 1 durante 2 min), `tero-<env>-alb-5xx` (errores: más de 5 respuestas 5xx en 5 min) y `tero-<env>-alb-latencia-p95` (rendimiento: p95 > 1 s en 5 min). Seguridad: los hallazgos HIGH/CRITICAL de ECR llegan por mail (SRV-1). No tienen `alarm_actions`: la regla `alarmas` de SRV-1 las manda por mail. Procedimiento de respuesta: `docs/runbooks/alertas.md`.
- **Seis servicios** (`ui`, `admin`, `catalog`, `carts`, `checkout`, `orders`) con el módulo reutilizable `modules/ecs-service`: task definition Fargate (0,25 vCPU, 512 MB), servicio con circuit breaker y rollback automático, log group `/tero-<env>/<servicio>` (7 días), registrado en el ALB público (ui, admin) o en el interno (el resto).
- **ALB público:** puerto 80 hacia `ui` (tienda) y puerto 8081 hacia `admin` (panel). Health check en `/health`.
- **ALB interno** (ADR-005): los microservicios se llaman a través de él, con un puerto por servicio: catalog 9001, carts 9002, checkout 9003 y orders 9004. Reemplaza los nombres de docker-compose (`http://catalog:8080` pasa a `http://<alb interno>:9001`); las variables de entorno son las mismas que en `docker-compose.yml`. Solo tiene IP privada y su security group acepta esos puertos solo desde la VPC.
- **Secretos** (ADR-004): las credenciales de PostgreSQL salen del secreto que gestiona RDS; las del admin (`tero-<env>/admin`: `username`, `password`, `jwt_secret`) las genera Terraform con `random_password` y se rotan subiendo `admin_secret_version` en el `.tfvars` del ambiente. La contraseña de RDS la rota AWS cada 7 días. Procedimientos en `docs/runbooks/rotacion-credenciales.md` (SEC-3).
- Tareas en subnets públicas con IP pública y `ecs-sg` (ADR-003). Execution role y task role: `LabRole` (el Learner Lab no permite crear roles).

| Variable | dev | test | prod |
|---|---|---|---|
| `service_desired_count` | 1 | 1 | 2 |
| `image_tag` | desde SSM | desde SSM | desde SSM |
| `admin_secret_version` | 1 | 1 | 1 |

### Versión desplegada: `image_tag` en SSM

`image_tag` es obligatoria y tiene que ser el SHA completo de un commit (la validación rechaza `latest`). El tag desplegado en cada ambiente vive en el parámetro de SSM `/tero/<env>/image_tag`:

- **CI-3** lo escribe después de un apply exitoso, con el SHA que acaba de publicar. Dev se despliega solo. Newman corre contra esa tienda y es el quality gate: si falla, Test y Prod no se tocan. Si pasa, Test y Prod se promueven a mano, y después de Test Newman vuelve a correr contra ese ambiente antes de ofrecer la aprobación de Prod. Cada uno tiene un revisor obligatorio en su Environment de GitHub (`test` y `prod`). El revisor de Test evita levantar ese ambiente en el Learner Lab sin querer. Los dos reciben el mismo SHA, sin construir de nuevo. `dev` no tiene revisor. Se configuran en **Settings → Environments**.
- **El workflow de Terraform** lo lee (`TF_VAR_image_tag`) para que un cambio de infraestructura no vuelva a una versión anterior de la aplicación.
- **Volver atrás (CI-4):** primero se escribe el SHA anterior en este parámetro y después el workflow de Terraform, en `main`, lo despliega. A mano no se hace apply. El procedimiento está en `docs/runbooks/rollback.md`.

El parámetro se crea a mano una sola vez por ambiente, con el SHA de imágenes que ya estén en ECR (único recurso fuera de Terraform junto con el bucket del estado):

```bash
aws ssm put-parameter --name /tero/dev/image_tag --type String --value <SHA>
```

A mano, para un plan local: `terraform plan -var-file=envs/dev.tfvars -var="image_tag=$(aws ssm get-parameter --name /tero/dev/image_tag --query Parameter.Value --output text)"`.

### Inicializar las bases (IAC-8)

RDS crea solo la base `orders`. `scripts/db-init.sh <env>` lanza una tarea one-off de ECS (imagen `postgres:16-alpine`, dentro de la VPC) que ejecuta `infra/db-init.sql`: crea `catalogdb`, `cartdb` y la tabla `cart_items`. Es idempotente. Al terminar reinicia `catalog` y `carts`, que en el primer despliegue arrancan antes de que existan sus bases.

**Primer despliegue de un ambiente:** apply (pipeline) → `scripts/db-init.sh <env>` → abrir el output `alb_url`.

**Riesgos aceptados:**

- **HTTP sin TLS** en el ALB: el laboratorio no tiene dominio ni certificado de ACM.
- **Panel de administración abierto en el puerto 8081**: lo protege el login con contraseña aleatoria. Mejora: limitar el puerto a las IPs del equipo.
- **`LabRole` como execution role y task role**: tiene más permisos de los necesarios. En una cuenta real irían dos roles de mínimo privilegio.
- **Secretos del admin en el estado de Terraform** (ADR-004): mitigado con el bucket privado y cifrado.

**Costo de dev:** seis tareas Fargate (≈ USD 0,07/h), dos ALB (≈ USD 0,05/h), ocho IPv4 públicas (≈ USD 0,04/h), RDS y Redis (≈ USD 0,04/h): unos USD 4,5 a 5 por día. Cuando no se usa, las tareas se bajan a 0 (`aws ecs update-service --desired-count 0`).

## Notificaciones: Lambda de alertas (SRV-1, ADR-006)

Módulo `modules/notifications`, instanciado en `notifications.tf`. Una Lambda (`tero-<env>-notifier`, Python 3.12) recibe eventos de EventBridge, arma un mensaje legible y lo publica en el tópico SNS `tero-<env>-alertas`, que lo manda por email (`alert_email` en el `.tfvars`).

| Regla de EventBridge | Qué detecta | Ambientes |
|---|---|---|
| `tero-<env>-ecs-tareas-fallidas` | Una tarea de un servicio se detiene con `TaskFailedToStart` o `EssentialContainerExited` (no los reemplazos normales de un deploy) | todos |
| `tero-<env>-alarmas` | Una alarma `tero-<env>-*` de CloudWatch pasa a `ALARM` o vuelve a `OK` (OBS-4) | todos |
| `tero-<env>-ecr-hallazgos` | El escaneo de ECR de una imagen `tero/*` termina con hallazgos CRITICAL o HIGH | solo donde `alert_on_ecr_findings = true` (dev), porque ECR es compartido |

- **Rol:** `LabRole` (el Learner Lab no permite crear roles). Logs de la Lambda en `/aws/lambda/tero-<env>-notifier`, 7 días.
- **Primer apply:** AWS manda un mail para confirmar la suscripción. Hasta que se confirma, SNS no entrega mensajes.
- **Empaquetado:** el provider `archive` genera `modules/notifications/build/notifier.zip` en el plan (ignorado por git). El workflow de Terraform lo guarda junto con el plan, porque el apply corre en otro job.

**Probar de punta a punta (SRV-2)**, sin romper nada:

```bash
cd infra
FN=$(terraform output -raw notifier_function_name)

# 1. Invocar la Lambda con eventos de ejemplo (ECR, tarea fallida, alarma)
for e in ecr-scan ecs-tarea alarma; do
  aws lambda invoke --function-name "$FN" --cli-binary-format raw-in-base64-out \
    --payload "file://modules/notifications/lambda/eventos/$e.json" /dev/stdout
done

# 2. Camino completo por EventBridge: forzar una alarma real a ALARM (OBS-4)
aws cloudwatch set-alarm-state --alarm-name <alarma tero-dev-*> --state-value ALARM --state-reason "Prueba SRV-2"
```

Cada invocación tiene que llegar como un email con el asunto `[tero-dev] …`. Los eventos de ejemplo están en `modules/notifications/lambda/eventos/`.
