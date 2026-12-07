# ADR-008: Una imagen por commit, promoción entre ambientes y rollback

- **Estado:** Aceptado
- **Tarjetas:** CI-2, CI-3, CI-4, IAC-3

## Contexto

Dos observaciones del auditor: "no hay forma de saber qué versión se está ejecutando" y "no se
puede repetir un despliegue de la misma manera dos veces". La letra pide pipelines para Dev, Test
y Prod, quality gates entre ambientes y que ningún artefacto se promueva si no cumple los umbrales.

Restricciones: cada ambiente encendido cuesta lo mismo que dev (unos USD 4,5 a 5 por día) y las
credenciales del lab vencen en 4 horas.

## Decisión

1. **Una imagen por commit, construida una sola vez.** Al integrar a `main`, cada servicio se
   construye, se escanea y se publica en ECR con el **SHA completo del commit** como tag. Los
   repositorios son `IMMUTABLE` y no existe `latest`. Test y Prod reciben exactamente la imagen
   que se probó en Dev, sin volver a construirla.
2. **La versión desplegada está registrada.** El parámetro de SSM `/tero/<env>/image_tag` guarda
   el SHA de cada ambiente. Lo escribe el pipeline después de cada despliegue y lo lee el workflow
   de Terraform, así un cambio de infraestructura no vuelve a una versión anterior. La variable
   `image_tag` solo acepta un SHA de 40 caracteres.
3. **Despliegue con Terraform y verificación** (`deploy.yml`, reutilizable para los tres
   ambientes): comprobar que la imagen existe en ECR, `terraform apply`, registrar la versión en
   SSM, inicializar las bases, esperar a que los seis servicios estén estables y **verificar que
   los seis corren el SHA nuevo**.
4. **Gates entre ambientes:** Dev se despliega solo. **Newman** corre el flujo de compra contra la
   tienda de Dev: si falla, no se promueve. Test y Prod se promueven a mano, cada uno con un
   revisor obligatorio en su Environment de GitHub; en Test lo pusimos para no levantar sin
   querer un ambiente que cuesta lo mismo que dev. Después de desplegar Test, **Newman vuelve a
   correr contra la tienda de Test**, y Prod depende de ese job: si falla, la aprobación de Prod
   ni siquiera se ofrece. Así ningún ambiente recibe un artefacto que no pasó las pruebas en el
   anterior, y la aprobación manual se suma a las pruebas en vez de reemplazarlas.
5. **Rollback en dos niveles:**
   - automático: el *circuit breaker* de ECS vuelve a la versión anterior si la nueva no arranca;
   - manual ([runbook](../runbooks/rollback.md)): se escribe el SHA anterior en SSM y se corre el
     workflow de Terraform sobre `main`. No se hace `apply` a mano.

## Alternativas descartadas

- **Tag `latest` o tags que se pisan:** no permiten saber qué corre ni volver atrás con certeza.
- **Construir la imagen en cada ambiente:** lo que llega a Prod no sería lo que se probó en Dev.
- **Desplegar con `aws ecs update-service` fuera de Terraform:** más rápido, pero el estado de
  Terraform y lo que corre quedarían distintos, y el próximo apply lo desharía.
- **Promoción automática a Test cuando pasa Newman:** cumple la letra, pero levantaría Test en
  cada merge, con su costo, aunque nadie lo vaya a usar.
- **Blue/green con CodeDeploy:** cambio sin cortes y vuelta atrás instantánea, pero agrega
  CodeDeploy, un segundo target group por servicio y roles que el lab no deja crear.

## Consecuencias

- Para saber qué corre en un ambiente alcanza con leer `/tero/<env>/image_tag` o la imagen de la
  task definition. El mismo SHA lleva al commit, al PR y al run del pipeline.
- Repetir un despliegue es volver a correr el workflow con el mismo SHA: el resultado es el mismo.
- El circuit breaker puede volver atrás solo y dejar SSM con el SHA nuevo. Por eso el pipeline
  verifica la versión desplegada y falla si algún servicio no la tiene (incidente de carts, #38).
- Un rollback manual tiene que esperar a que termine el run de CI del último merge: si no, ese run
  vuelve a escribir SSM.
- La política de ciclo de vida de ECR guarda las últimas 10 imágenes por servicio. Si Prod queda
  mucho tiempo en una versión vieja, esa imagen podría borrarse. Mejora: un tag `prod-<SHA>`
  excluido de la limpieza.
- Mergear varios PRs seguidos genera varios runs. GitHub deja esperando solo el último y cancela
  los intermedios.
