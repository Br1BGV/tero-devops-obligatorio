# Runbook: volver a la versión anterior (CI-4)

La versión que corre en un ambiente es el SHA de un commit, guardado en `/tero/<env>/image_tag` y publicado en ECR. No se usa `latest` y el tag no se puede reemplazar. Volver atrás es desplegar otra vez un SHA que ya está en el registro, sin construir una imagen nueva.

Los ejemplos usan `dev`. El workflow de Terraform lee `/tero/dev/image_tag` y aplica ese ambiente. Test y prod no salen de ese workflow.

## Cuándo usarlo

Hay dos casos distintos.

**La versión nueva ni siquiera arranca.** ECS tiene un circuit breaker: si las tareas nuevas no pasan el health check, vuelve solo a la task definition anterior. No hay que construir nada. SSM sigue con el SHA que falló. Los pasos de abajo lo dejan en el SHA anterior.

**La versión nueva arranca, pero funciona mal.** El circuit breaker no interviene, porque las tareas están sanas. Los pasos son los mismos.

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

## 2. Primero SSM, después el workflow

La infra la aplica el pipeline. A mano, en el camino normal, no se hace `terraform apply`. Primero se guarda el SHA anterior. El workflow lee ese parámetro (`TF_VAR_image_tag`) y despliega justo esa versión, así SSM y lo que queda corriendo no se separan.

```bash
aws ssm put-parameter --name /tero/dev/image_tag --type String \
  --value "$ANTERIOR" --overwrite
```

Si las credenciales del lab están vencidas:

```bash
lab-login --github
```

Después, en GitHub: **Actions → Terraform → Run workflow → main**.

Cuando el apply termine:

```bash
aws ecs wait services-stable --cluster tero-dev \
  --services ui admin catalog carts checkout orders
```

### Plan B, si GitHub Actions no anda

Desde `infra/`, mirar el plan antes de aplicar. Si aparece otro cambio además de la imagen de los seis servicios, no aplicar.

```bash
cd infra
terraform init -input=false -backend-config=envs/dev.backend.hcl
terraform plan -input=false \
  -var-file=envs/dev.tfvars \
  -var="image_tag=${ANTERIOR}"
terraform apply -input=false \
  -var-file=envs/dev.tfvars \
  -var="image_tag=${ANTERIOR}"
```

El `apply` usa el mismo SHA que ya quedó en SSM. Después, el `aws ecs wait` de arriba.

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

Las seis líneas tienen que terminar en `:ANTERIOR`. Después, desde `infra/`, contra la URL pública de la tienda. Si viniste por el workflow y esa carpeta no está inicializada: `terraform init -input=false -backend-config=envs/dev.backend.hcl`.

```bash
ALB_URL="$(terraform output -raw alb_url)"
curl -fsS "$ALB_URL/health"
npx --yes newman@6 run ../tests/newman/flujo-compra.postman_collection.json --env-var baseUrl="$ALB_URL"
```

## Si algo sale mal

| Síntoma | Causa probable | Qué hacer |
|---|---|---|
| `ImageNotFound` al aplicar | Ese SHA ya no está en ECR | Elegir el SHA anterior que sí exista en los seis repositorios y repetir desde el paso 2 |
| El paso *Credenciales del Learner Lab* falla | Los secrets de GitHub vencieron | `lab-login --github` y volver a correr el workflow |
| `services-stable` no termina | El circuit breaker revirtió el despliegue | Ver los eventos del servicio. La imagen elegida no arranca |
| El plan local muestra más que el cambio de imagen | Hay otro cambio de infra pendiente | No aplicar. Resolver ese cambio por el pipeline |
| Newman falla y las imágenes sí son las anteriores | El fallo no era la versión | El rollback ya está hecho. Seguir con los logs en `/tero-dev/<servicio>` |
