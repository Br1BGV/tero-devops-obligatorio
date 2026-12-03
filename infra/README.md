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
- **`scan_on_push`**: escaneo básico de vulnerabilidades en ECR para cada imagen publicada. Complementa a Trivy, que corta el pipeline antes de publicar.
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
