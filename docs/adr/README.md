# Decisiones de diseño

Cada archivo de esta carpeta es una decisión que tomamos y por qué no elegimos otra cosa. Están aceptadas. No hay ADR-001: la primera que escribimos fue la del estado de Terraform.

| ADR | De qué se trata |
| --- | --- |
| [ADR-002](ADR-002-estado-terraform-y-labrole.md) | El estado de Terraform vive en S3, uno por ambiente, y usamos el rol `LabRole` porque el lab no deja crear roles. |
| [ADR-003](ADR-003-red-tareas-ecs-en-subnets-publicas.md) | Una red por ambiente. Las tareas salen a internet por IP pública. La base y Redis quedan en subnets privadas. |
| [ADR-004](ADR-004-gestion-de-secretos-en-la-nube.md) | Las contraseñas van a Secrets Manager. No quedan en los `.tfvars` ni en el repo. |
| [ADR-005](ADR-005-alb-interno-en-lugar-de-cloud-map.md) | Los servicios se hablan por un balanceador interno. Cloud Map no está permitido en el lab. |
| [ADR-006](ADR-006-lambda-de-alertas.md) | Una Lambda avisa cuando ECR, ECS o una alarma marcan un problema. |
