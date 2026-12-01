# ADR-004: Gestión de secretos en la nube

- **Estado:** Aceptado
- **Fecha:** 2026-11-30
- **Tarjeta:** SEC-2

## Contexto

En local, los secretos de Tero vienen del archivo `.env`, que no se versiona (SEC-1). En AWS no hay `.env`: las tareas de ECS tienen que recibir los secretos de otro lado, sin que estén en el repositorio, en las imágenes ni en el estado de Terraform sin cifrar (letra, sección 7).

Secretos que usa la aplicación:

| Secreto | Servicios |
|---|---|
| Usuario y contraseña de PostgreSQL | catalog, carts, orders, admin |
| Usuario, contraseña y clave JWT del panel de administración | admin |
| Credenciales de AWS para el pipeline | GitHub Actions (resuelto en IAC-6 con GitHub Secrets) |

## Decisión

Usar **AWS Secrets Manager** para los secretos de la aplicación.

1. **Contraseña de RDS gestionada por AWS.** La instancia se crea con `manage_master_user_password = true`: RDS genera la contraseña y la guarda en un secreto de Secrets Manager con las claves `username` y `password`. Terraform nunca conoce el valor; en el estado solo queda el ARN del secreto.
2. **Secretos del admin generados por Terraform.** `random_password` genera la contraseña y la clave JWT, y se guardan en un secreto `tero-<ambiente>/admin` con las claves `username`, `password` y `jwt_secret`. El usuario es una variable no sensible. El valor generado queda en el estado de Terraform, que está cifrado (SSE-S3) en un bucket privado y versionado (ADR-002).
3. **ECS inyecta los secretos al arrancar cada tarea.** La task definition declara, en el bloque `secrets`, qué variable de entorno sale de qué clave de qué secreto (por ejemplo, `RETAIL_CATALOG_PERSISTENCE_PASSWORD` sale de `<arn>:password::`). ECS los lee con LabRole y se los pasa al contenedor. Los valores no aparecen en la task definition, en la consola ni en los logs.
4. **Redis sin contraseña, protegido por la red.** Redis está en subnets privadas y `redis-sg` solo acepta conexiones de las tareas de ECS (ADR-003).

Variables que recibe cada servicio:

| Servicio | Variables desde Secrets Manager |
|---|---|
| catalog | `RETAIL_CATALOG_PERSISTENCE_USER`, `RETAIL_CATALOG_PERSISTENCE_PASSWORD` |
| carts | `CART_POSTGRES_USER`, `CART_POSTGRES_PASSWORD` |
| orders | `RETAIL_ORDERS_PERSISTENCE_USERNAME`, `RETAIL_ORDERS_PERSISTENCE_PASSWORD` |
| admin | `DB_USER`, `DB_PASSWORD`, `ADMIN_USERNAME`, `ADMIN_PASSWORD`, `ADMIN_JWT_SECRET` |

Son los mismos nombres que usa `docker-compose.yml`, así que la aplicación no cambia entre local y nube.

## Alternativas descartadas

- **SSM Parameter Store (`SecureString`):** gratuito y suficiente para guardar valores, pero RDS no puede generar ni rotar su contraseña ahí. Secrets Manager es además lo que se usó en el curso.
- **Contraseña de RDS como variable de Terraform o en un `.tfvars`:** quedaría en el repositorio o tendría que pasarse a mano en cada ejecución del pipeline.
- **Valores efímeros y argumentos write-only de Terraform (≥ 1.11)** para los secretos del admin: evitan que el valor quede en el estado, pero suman complejidad. Queda como mejora: el estado ya está cifrado y con acceso restringido.
- **Redis con AUTH:** ElastiCache exige cifrado en tránsito para usar contraseña, y `checkout` se conecta con `redis://` sin TLS; habría que cambiar la aplicación.

## Consecuencias

- Ningún secreto de la aplicación está en el repositorio, en las imágenes ni en las task definitions. La contraseña de la base no está ni siquiera en el estado de Terraform.
- **Rotación:** AWS rota la contraseña de RDS cada 7 días por defecto. Las tareas leen el secreto al arrancar, así que después de una rotación hay que forzar un nuevo despliegue de catalog, carts, orders y admin (`aws ecs update-service --force-new-deployment` o un nuevo apply).
- Si alguien lee el estado de Terraform con permisos sobre el bucket, puede ver los secretos del admin. Se mitiga con el bucket privado y cifrado, y queda la mejora de valores efímeros.
- Redis no tiene autenticación: su protección depende de la red y de `redis-sg`. Riesgo aceptado para el alcance del proyecto.
- Costo: USD 0,40 por secreto por mes (dos secretos por ambiente).
- LabRole debe poder leer los secretos (`secretsmanager:GetSecretValue`); se verifica al desplegar ECS (IAC-3).
