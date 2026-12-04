# Runbook: rotación de credenciales

Qué credenciales tiene Tero en AWS, cuándo cambian y qué hacer después de cada cambio para
que los servicios sigan funcionando. El diseño está en ADR-004.

## Inventario

| Credencial | Dónde vive | Quién la genera | Cuándo cambia | La usan |
|---|---|---|---|---|
| Usuario y contraseña de RDS | Secreto `rds!db-…` en Secrets Manager | RDS (`manage_master_user_password`) | Sola, cada 7 días | catalog, carts, orders, admin, db-init |
| Usuario, contraseña y clave JWT del admin | Secreto `tero-{env}/admin` | Terraform (`random_password`) | Solo cuando se reemplaza a propósito | admin |
| Credenciales de AWS del pipeline | Secrets del repositorio en GitHub | AWS Academy (Learner Lab) | Vencen con cada sesión del lab (4 horas como máximo) | `terraform.yml`, `ci.yml` |

`{env}` es `dev`, `test` o `prod`. En los ejemplos se usa `dev`.

Regla general: **ECS lee los secretos una sola vez, al arrancar cada tarea.** Si un secreto
cambia, las tareas que ya están corriendo siguen con el valor viejo hasta que se reemplazan.
Por eso cada rotación termina con un nuevo despliegue de los servicios que usan ese secreto.

## 1. Contraseña de RDS (rotación automática)

### Qué pasa

RDS cambia la contraseña del usuario maestro cada 7 días y actualiza el secreto. Las
conexiones abiertas siguen funcionando, pero cualquier conexión nueva con la contraseña vieja
falla. Los servicios abren conexiones nuevas todo el tiempo, así que en algún momento
después de la rotación catalog, carts, orders y admin empiezan a fallar.

Síntoma: errores `password authentication failed for user` en los logs, respuestas 500 en la
tienda y tareas que reinician por health check.

### Cuándo toca

```bash
SECRET_ARN="$(aws rds describe-db-instances --db-instance-identifier tero-dev-postgres \
  --query 'DBInstances[0].MasterUserSecret.SecretArn' --output text)"

aws secretsmanager describe-secret --secret-id "$SECRET_ARN" \
  --query '{Ultima:LastRotatedDate,Proxima:NextRotationDate}'
```

En dev, la próxima rotación es el **09/12/2026**. La siguiente cae el 16/12, dentro del
período de defensa.

### Procedimiento después de una rotación

1. Forzar un nuevo despliegue de los cuatro servicios que usan la base:
   ```bash
   for svc in catalog carts orders admin; do
     aws ecs update-service --cluster tero-dev --service "$svc" \
       --force-new-deployment --query 'service.serviceName' --output text
   done
   ```
2. Esperar a que queden estables (unos minutos):
   ```bash
   aws ecs wait services-stable --cluster tero-dev --services catalog carts orders admin
   ```
3. Verificar que no haya errores de autenticación desde el despliegue:
   ```bash
   DESDE=$(( ($(date +%s) - 900) * 1000 ))   # últimos 15 minutos
   for svc in catalog carts orders admin; do
     echo "== $svc"
     aws logs filter-log-events --log-group-name "/tero-dev/$svc" --start-time "$DESDE" \
       --filter-pattern '"password authentication failed"' --query 'length(events)'
   done
   ```
   Todos tienen que dar `0`.
4. Probar el flujo de compra contra el ALB:
   ```bash
   ALB_URL="$(cd infra && terraform output -raw alb_url)"
   npx --yes newman@6 run tests/newman/flujo-compra.postman_collection.json --env-var baseUrl="$ALB_URL"
   ```

### Antes de una demo o de la defensa

Para no depender de la fecha programada, se puede rotar a mano el día anterior y redesplegar
con calma:

```bash
aws secretsmanager rotate-secret --secret-id "$SECRET_ARN"
aws secretsmanager describe-secret --secret-id "$SECRET_ARN" --query LastRotatedDate
```

Cuando `LastRotatedDate` cambie, seguir el procedimiento anterior desde el paso 1.

## 2. Secretos del panel de administración

### Qué pasa

Terraform genera la contraseña y la clave JWT una sola vez y no las vuelve a cambiar en los
applies siguientes. Se rotan solo si se filtraron o si alguien deja el equipo.

Cambiar la clave JWT invalida las sesiones abiertas del panel: hay que volver a iniciar sesión.

### Procedimiento

La infraestructura la aplica el pipeline, así que la rotación también entra por un PR:

1. En una rama `fix/rotar-admin-{env}`, subir en uno `admin_secret_version` en
   `infra/envs/{env}.tfvars`. Esa variable es el `keeper` de los dos `random_password`
   (`infra/secrets.tf`): cuando cambia, Terraform genera valores nuevos.
2. En el PR, el plan tiene que mostrar el reemplazo de `random_password.admin` y
   `random_password.admin_jwt`, y la actualización de `aws_secretsmanager_secret_version.admin`.
   Nada más.
3. Después del merge y del apply, forzar un nuevo despliegue del admin, porque la task
   definition no cambia y ECS no lo hace solo:
   ```bash
   aws ecs update-service --cluster tero-dev --service admin --force-new-deployment \
     --query 'service.serviceName' --output text
   aws ecs wait services-stable --cluster tero-dev --services admin
   ```
4. Ver la contraseña nueva en la consola de Secrets Manager (`tero-dev/admin`, *Retrieve
   secret value*) e iniciar sesión en el puerto 8081. No copiarla en chats, issues ni PRs.

No modificar el secreto a mano con `put-secret-value`: el siguiente apply lo pisaría con el
valor que tiene Terraform en el estado.

Nota: el PR que agregó `admin_secret_version` (SEC-3) ya rotó una vez los secretos de los
ambientes existentes, porque agregar los `keepers` reemplaza los dos `random_password`.

## 3. Credenciales del Learner Lab

Vencen con cada sesión del lab. El procedimiento (`lab-login --github`) está en
[credenciales-learner-lab.md](credenciales-learner-lab.md).

Si las credenciales se filtraron, el lab no permite revocarlas: vencen solas al terminar la
sesión (4 horas como máximo). Mientras tanto, revisar en la consola que no aparezcan recursos
que el equipo no creó. Nunca usar **Reset**: borra toda la infraestructura.

## Si algo sale mal

| Síntoma | Causa probable | Qué hacer |
|---|---|---|
| Tareas en `STOPPED` con `ResourceInitializationError` y `secretsmanager` en el motivo | LabRole no puede leer el secreto, o el ARN cambió | Revisar `stoppedReason` en ECS y que el secreto exista |
| `password authentication failed` después de redesplegar | La tarea arrancó antes de que terminara la rotación | Esperar a que `LastRotatedDate` cambie y redesplegar otra vez |
| El servicio no termina de quedar estable | El circuit breaker revirtió el despliegue | Ver los eventos del servicio y los logs en `/tero-dev/{servicio}` |
| No se puede entrar al admin con la contraseña nueva | El admin sigue con la tarea vieja | Paso 3 de la sección 2 |
