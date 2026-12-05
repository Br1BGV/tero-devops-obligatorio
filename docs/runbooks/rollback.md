# Runbook: volver a la versión anterior (CI-4)

La versión que corre en un ambiente es el SHA de un commit, guardado en `/tero/<env>/image_tag` y publicado en ECR. No se usa `latest` y el tag no se puede reemplazar. Volver atrás es desplegar otra vez un SHA que ya está en el registro, sin construir una imagen nueva.

Los ejemplos usan `dev`. Para test o prod, cambiar el nombre del cluster (`tero-test`, `tero-prod`) y el parámetro de SSM.

## Cuándo usarlo

Hay dos casos distintos.

**La versión nueva ni siquiera arranca.** ECS tiene un circuit breaker: si las tareas nuevas no pasan el health check, vuelve solo a la task definition anterior. No hay que construir nada. Igual hay que dejar SSM y Terraform apuntando a ese SHA anterior. Si no, el próximo apply vuelve a desplegar la versión que falló.

**La versión nueva arranca, pero funciona mal.** El circuit breaker no interviene, porque las tareas están sanas. Hay que hacer el rollback a mano, con los pasos de abajo.

## 1. Anotar la versión actual y la anterior

```bash
ACTUAL="$(aws ssm get-parameter --name /tero/dev/image_tag --query Parameter.Value --output text)"
echo "Corriendo: $ACTUAL"

aws ecr describe-images --repository-name tero/ui \
  --query 'sort_by(imageDetails,& imagePushedAt)[*].imageTags[0]' --output text
```

La lista sale en orden de publicación. `ANTERIOR` es el SHA de 40 caracteres que está justo antes de `ACTUAL`. Tiene que existir en los seis repositorios:

```bash
ANTERIOR=<sha anterior>
for repo in ui admin catalog carts checkout orders; do
  aws ecr describe-images --repository-name "tero/${repo}" \
    --image-ids "imageTag=${ANTERIOR}" --query 'imageDetails[0].imageTags[0]' --output text
done
```

Si alguno responde que la imagen no existe, no se puede volver a ese SHA: el ciclo de vida de ECR solo guarda las últimas 10 imágenes de cada repositorio.

## 2. Desplegar ese SHA

Desde `infra/`, con las credenciales del lab vigentes:

```bash
cd infra
terraform init -input=false -backend-config=envs/dev.backend.hcl
terraform apply -input=false -auto-approve \
  -var-file=envs/dev.tfvars \
  -var="image_tag=${ANTERIOR}"
```

El plan tiene que limitarse a una revisión nueva de las seis task definitions, con la imagen `…/tero/<servicio>:${ANTERIOR}`. Si aparece otro cambio, no aplicar.

Esperar a que las seis tareas nuevas reemplacen a las viejas:

```bash
aws ecs wait services-stable --cluster tero-dev \
  --services ui admin catalog carts checkout orders
```

Recién entonces actualizar el registro, para que un apply posterior no vuelva a la versión mala:

```bash
aws ssm put-parameter --name /tero/dev/image_tag --type String \
  --value "$ANTERIOR" --overwrite
```

## 3. Comprobar que quedó esa versión

```bash
for svc in ui admin catalog carts checkout orders; do
  td="$(aws ecs describe-services --cluster tero-dev --services "$svc" \
    --query 'services[0].deployments[?status==`PRIMARY`].taskDefinition | [0]' --output text)"
  imagen="$(aws ecs describe-task-definition --task-definition "$td" \
    --query 'taskDefinition.containerDefinitions[0].image' --output text)"
  echo "$svc $imagen"
done
```

Las seis líneas tienen que terminar en `:ANTERIOR`. Después, contra la URL pública de la tienda:

```bash
ALB_URL="$(terraform output -raw alb_url)"
curl -fsS "$ALB_URL/health"
npx --yes newman@6 run ../tests/newman/flujo-compra.postman_collection.json --env-var baseUrl="$ALB_URL"
```

## Si algo sale mal

| Síntoma | Causa probable | Qué hacer |
|---|---|---|
| `ImageNotFound` al aplicar | Ese SHA ya no está en ECR | Elegir el SHA anterior que sí exista en los seis repositorios |
| `services-stable` no termina | El circuit breaker revirtió el despliegue | Ver los eventos del servicio. La imagen elegida no arranca |
| El apply siguiente vuelve a la versión mala | SSM sigue con el SHA nuevo | Repetir el `put-parameter` del paso 2 |
| Newman falla y las imágenes sí son las anteriores | El fallo no era la versión | El rollback ya está hecho. Seguir con los logs en `/tero-dev/<servicio>` |
