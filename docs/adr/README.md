# Decisiones de diseño

Cada archivo de esta carpeta es una decisión que tomamos, por qué y qué alternativas descartamos. Todas están aceptadas. Cada una dice en qué condiciones convendría revisarla: en las consecuencias están las mejoras pendientes y lo que cambiaría en una cuenta de AWS sin las restricciones del Learner Lab.

| ADR | De qué se trata |
| --- | --- |
| [ADR-001](ADR-001-estrategia-de-ramas-github-flow.md) | GitHub Flow: `main` siempre desplegable, ramas cortas y PR con revisión del otro integrante. |
| [ADR-002](ADR-002-estado-terraform-y-labrole.md) | El estado de Terraform vive en S3, uno por ambiente, y usamos el rol `LabRole` porque el lab no deja crear roles. |
| [ADR-003](ADR-003-red-tareas-ecs-en-subnets-publicas.md) | Una red por ambiente. Las tareas salen a internet por IP pública. La base y Redis quedan en subnets privadas. |
| [ADR-004](ADR-004-gestion-de-secretos-en-la-nube.md) | Las contraseñas van a Secrets Manager. No quedan en los `.tfvars` ni en el repo. |
| [ADR-005](ADR-005-alb-interno-en-lugar-de-cloud-map.md) | Los servicios se hablan por un balanceador interno. Cloud Map no está permitido en el lab. |
| [ADR-006](ADR-006-lambda-de-alertas.md) | Una Lambda avisa cuando ECR, ECS o una alarma marcan un problema. |
| [ADR-007](ADR-007-observabilidad-con-cloudwatch.md) | Observabilidad con CloudWatch: logs JSON, métricas a partir de los logs, dashboard y alarmas. Por qué no se recolecta `/metrics`. |
| [ADR-008](ADR-008-promocion-de-versiones-y-rollback.md) | Una imagen por commit, la versión de cada ambiente en SSM, Newman como gate, aprobación en Test y Prod, y rollback. |
| [ADR-009](ADR-009-ecs-fargate-como-orquestador.md) | ECS Fargate como orquestador, en lugar de EKS o EC2. |
| [ADR-010](ADR-010-herramientas-de-seguridad-y-calidad.md) | Semgrep, Gitleaks, Trivy y Newman: qué controla cada uno y con qué umbral. |
