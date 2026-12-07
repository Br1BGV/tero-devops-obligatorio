# Diagramas

Tres vistas del proyecto: la arquitectura en AWS, el pipeline de CI/CD y el modelo de
ramificación. Están en Mermaid para que GitHub los dibuje directamente y para que se
actualicen en el mismo PR que cambia lo que describen.

Convención: `{env}` es `dev`, `test` o `prod`. Las líneas punteadas son tráfico de
plataforma (imágenes, secretos, logs) o pasos todavía planificados, según se aclara en cada
diagrama.

## 1. Arquitectura en AWS (un ambiente)

Cada ambiente es una copia de este diagrama con su propia VPC y su propio estado de
Terraform. ECR y el bucket de estado son compartidos por los tres.

```mermaid
flowchart LR
    cliente([Cliente de la tienda])
    operador([Operador del admin])

    subgraph aws["AWS us-east-1 · cuenta del Learner Lab · LabRole"]
        direction LR

        subgraph vpc["VPC tero-{env} · 10.10.0.0/16 · sin NAT Gateway (ADR-003)"]
            direction LR
            igw[Internet Gateway]

            subgraph pub["Subnets públicas · us-east-1a y us-east-1b"]
                direction TB
                alb["ALB tero-{env}<br/>:80 → ui · :8081 → admin<br/>health check /health"]

                subgraph ecs["ECS Fargate · cluster tero-{env} · Container Insights"]
                    direction TB
                    ui[ui]
                    admin[admin]
                    catalog[catalog]
                    carts[carts]
                    checkout[checkout]
                    orders[orders]
                end

                dbinit["Tarea one-off db-init<br/>postgres:16-alpine"]
            end

            subgraph priv["Subnets privadas · us-east-1a y us-east-1b · sin salida a internet"]
                direction TB
                rds[("RDS PostgreSQL<br/>tero-{env}-postgres")]
                redis[("ElastiCache Redis<br/>tero-{env}-redis")]
            end

            ialb["ALB interno tero-{env}-internal<br/>catalog :9001 · carts :9002<br/>checkout :9003 · orders :9004"]
        end

        ecr[("ECR tero/*<br/>tag = SHA del commit")]
        secrets["Secrets Manager<br/>credenciales de RDS<br/>tero-{env}/admin"]
        ssm["SSM Parameter Store<br/>/tero/{env}/image_tag"]
        s3[("S3 tero-tfstate-…<br/>estado de Terraform")]

        subgraph obs["Observabilidad · CloudWatch (ADR-007)"]
            direction TB
            logs["CloudWatch Logs<br/>/tero-{env}/{servicio}<br/>logs JSON"]
            metricas["Métricas<br/>AWS/ECS · Container Insights · ALB<br/>Tero/tero-{env}: Requests, Errors, Latency<br/>(metric filters sobre los logs)"]
            dashboard["Dashboard tero-{env}"]
            alarmas["Alarmas<br/>ui-sin-hosts-sanos · alb-5xx<br/>alb-latencia-p95"]
        end

        subgraph srv["Serverless · notificaciones (ADR-006)"]
            direction TB
            eb["EventBridge<br/>ecs-tareas-fallidas · alarmas<br/>ecr-hallazgos (un solo ambiente)"]
            lambda["Lambda tero-{env}-notifier<br/>Python"]
            sns["SNS tero-{env}-alertas"]
        end
    end

    equipo([Equipo · mail])

    cliente -->|HTTP :80| igw
    operador -->|HTTP :8081| igw
    igw --> alb
    alb -->|:8080| ui
    alb -->|:8080| admin

    ui -->|":9001-9004"| ialb
    checkout -->|":9004"| ialb
    ialb -->|:8080| catalog
    ialb -->|:8080| carts
    ialb -->|:8080| checkout
    ialb -->|:8080| orders

    catalog -->|:5432| rds
    carts -->|:5432| rds
    orders -->|:5432| rds
    admin -->|:5432| rds
    dbinit -->|crea bases y usuarios| rds
    checkout -->|:6379| redis

    ecs -.->|"pull de imágenes (IP pública)"| ecr
    ecs -.->|secretos inyectados al arrancar| secrets
    ecs -.->|logs awslogs| logs

    logs -->|metric filters| metricas
    ecs -.->|CPU, memoria, red| metricas
    alb -.->|hosts sanos, 5xx, latencia| metricas
    metricas --> dashboard
    metricas --> alarmas

    ecs -.->|tarea detenida por error| eb
    alarmas -->|cambio a ALARM / OK| eb
    ecr -.->|resultado del scan| eb
    eb --> lambda
    lambda -->|mensaje legible| sns
    sns -->|suscripción email| equipo
```

Puntos que conviene saber leer en el diagrama:

- **Sin NAT Gateway.** Las tareas de ECS van en las subnets públicas con IP pública para
  llegar a ECR, Secrets Manager y CloudWatch por el Internet Gateway. Lo que las protege es
  el security group: solo aceptan el puerto 8080 desde los dos ALB y entre ellas. RDS y Redis
  quedan en las subnets privadas, sin ruta a internet, y solo aceptan tráfico desde el
  security group de ECS. La justificación está en ADR-003.
- **Comunicación entre servicios.** La ui y checkout llaman a catalog, carts, checkout y orders a
  través de un ALB interno, con un puerto por servicio. Son las mismas variables de entorno que en
  `docker-compose.yml`, con otra URL. Cloud Map no está permitido en el Learner Lab (ADR-005).
- **Secretos.** Las credenciales de RDS las genera y rota AWS. El usuario, la contraseña y el
  JWT del admin los genera Terraform (`tero-{env}/admin`). ECS los inyecta como variables de
  entorno al arrancar la tarea; no pasan por el repositorio ni por la task definition en claro
  (ADR-004).
- **Qué versión corre.** La task definition usa la imagen `tero/{servicio}:{SHA}` y el SHA sale
  del parámetro `/tero/{env}/image_tag`.
- **Observabilidad.** Los seis servicios escriben logs JSON en CloudWatch Logs. De esos logs
  salen, con metric filters, las métricas de aplicación (`Requests`, `Errors`, `Latency` en el
  namespace `Tero/tero-{env}`); las de infraestructura vienen de ECS, Container Insights y el
  ALB. El dashboard `tero-{env}` junta las dos. Las tres alarmas no tienen `alarm_actions`:
  sus cambios de estado los toma EventBridge (ADR-007, runbook en `docs/runbooks/alertas.md`).
- **Serverless.** EventBridge tiene tres reglas: tareas de ECS que no arrancan o se caen,
  cambios de estado de las alarmas del ambiente y resultados del escaneo de ECR (esta última
  activa en un solo ambiente, porque ECR es compartido). Las tres disparan la Lambda
  `tero-{env}-notifier`, que arma un mensaje legible y lo publica en el tópico SNS
  `tero-{env}-alertas`, suscrito por mail. El propósito y la demo están en ADR-006.
- **Reglas de los security groups.** ALB público: 80 y 8081 desde internet. ALB interno:
  9001-9004 desde la VPC. ECS: 8080 desde los dos ALB y desde sí mismo. RDS: 5432 desde
  ECS. Redis: 6379 desde ECS.

## 2. Pipeline de CI/CD

Hay tres workflows: `ci.yml` (aplicación), `terraform.yml` (infraestructura) y
`security-ci.yml`. El tercero repite los escaneos de `ci.yml` y no se dibuja aparte.

```mermaid
flowchart TB
    rama["Rama corta<br/>feature/* · fix/* · docs/*"] --> pr[Pull Request hacia main]

    subgraph prchecks["Checks del PR (obligatorios para mergear)"]
        direction LR
        subgraph ciPR["ci.yml"]
            direction TB
            build["build × 6 servicios"]
            test["test × 6 servicios"]
            semgrep["Semgrep · SAST"]
            gitleaks["Gitleaks · secretos"]
            trivyfs["Trivy fs · dependencias"]
        end
        subgraph tfPR["terraform.yml · solo si cambia infra/"]
            direction TB
            validate["validate · fmt y validate<br/>stacks dev y shared"]
            planPR["plan · se publica como<br/>comentario en el PR"]
            validate --> planPR
        end
    end

    pr --> prchecks
    prchecks --> gate{"1 aprobación de otro integrante<br/>y todos los checks en verde"}
    gate -->|squash and merge| main[(main)]

    subgraph ciMain["ci.yml · push a main"]
        direction TB
        rerun["build, test y escaneos<br/>de nuevo sobre main"]
        publish["publish × 6<br/>build → Trivy image HIGH/CRITICAL → push"]
        rerun --> publish
    end

    subgraph tfMain["terraform.yml · push a main, si cambia infra/"]
        direction TB
        leeTag["lee /tero/dev/image_tag<br/>de SSM"]
        planMain["plan → artefacto .tfplan"]
        apply["apply del mismo .tfplan<br/>GitHub Environment dev / shared"]
        leeTag --> planMain --> apply
    end

    main --> ciMain
    main --> tfMain
    publish --> ecr[("ECR tero/{servicio}:{SHA}<br/>tag inmutable")]
    apply --> dev[Ambiente Dev]

    subgraph ci3["CI-3 · ci.yml después de publish"]
        direction TB
        applyDev["apply Dev<br/>mismo SHA"]
        newman{"Newman contra alb_url de Dev<br/>flujo de compra"}
        aprobacionTest{"Aprobación manual<br/>Environment test"}
        applyTest["apply Test<br/>mismo SHA"]
        newmanTest{"Newman contra alb_url de Test<br/>flujo de compra"}
        aprobacionProd{"Aprobación manual<br/>Environment prod"}
        applyProd["apply Prod<br/>mismo SHA"]
        applyDev --> newman -->|pasa| aprobacionTest --> applyTest --> newmanTest -->|pasa| aprobacionProd --> applyProd
    end

    ecr -.-> applyDev
```

Cómo leerlo:

- **Una sola imagen por commit.** `publish` construye, escanea y sube la imagen con el SHA
  del commit como tag. Si el tag ya existe, no la vuelve a subir. Los ambientes se diferencian
  solo por el SHA que tiene cada parámetro `/tero/{env}/image_tag`, así que lo que llega a
  Prod es el mismo artefacto que Newman probó en Dev.
- **Trivy corta antes de publicar.** Una vulnerabilidad HIGH o CRITICAL con parche disponible
  hace fallar el job y la imagen no llega a ECR. Las excepciones están justificadas en
  `docs/dso-excepciones.md`.
- **La infraestructura la aplica el pipeline.** En el PR solo hay plan; el apply corre después
  del merge y usa el mismo plan que se generó en ese run.
- **CI-3 promueve el SHA publicado.** Después del push a ECR despliega Dev y corre Newman
  contra esa tienda. Si pasa, Test espera la aprobación de su Environment, aplica el mismo SHA
  y Newman corre de nuevo, ahora contra Test. Solo si pasa, Prod espera su aprobación y aplica
  el mismo SHA, sin construir de nuevo. Las aprobaciones se suman a las pruebas: el gate de
  calidad entre ambientes es siempre Newman.

## 3. Modelo de ramificación: GitHub Flow

El detalle y la justificación están en `docs/estrategia-ramificacion.md`. El gráfico usa PRs
reales del repositorio (los nombres de rama de #25 y #27 están simplificados).

```mermaid
gitGraph
    commit id: "base del proyecto"
    branch feature/network
    checkout feature/network
    commit id: "IAC-2 red"
    checkout main
    merge feature/network id: "PR #14"
    branch feature/sec-2-secretos
    checkout feature/sec-2-secretos
    commit id: "ADR-004"
    checkout main
    branch feature/iac-7-ecr
    checkout feature/iac-7-ecr
    commit id: "ECR compartido"
    checkout main
    merge feature/sec-2-secretos id: "PR #19"
    merge feature/iac-7-ecr id: "PR #20"
    branch feature/iac-4
    checkout feature/iac-4
    commit id: "RDS y Redis"
    checkout main
    merge feature/iac-4 id: "PR #25 squash"
    branch feature/ci-2
    checkout feature/ci-2
    commit id: "push a ECR"
    checkout main
    merge feature/ci-2 id: "PR #27 squash"
    branch feature/iac-3-ecs
    checkout feature/iac-3-ecs
    commit id: "ECS y ALB"
    checkout main
    merge feature/iac-3-ecs id: "PR #31 squash"
    branch fix/iac-3-sin-cloud-map
    checkout fix/iac-3-sin-cloud-map
    commit id: "ALB interno" type: HIGHLIGHT
```

- `main` es la única rama de larga vida y está protegida: no admite push directo, exige un PR
  con una aprobación de alguien distinto del autor y los checks de `ci.yml` en verde, sin
  excepciones para administradores.
- Las ramas se nombran `feature/`, `fix/` o `docs/` y se borran al mergear.
- Hasta el PR #24 se mergeaba con merge commit. Desde el PR #25 se usa **squash and merge**:
  cada tarjeta del tablero queda como un único commit en `main`, con el número de PR en el
  mensaje. Mermaid dibuja el squash como un merge, pero en el historial real es un solo
  commit.
- Dos PRs pueden avanzar en paralelo (por ejemplo, #19 y #20), y cada uno se valida por
  separado antes de integrarse.
