# Lecciones aprendidas

Cosas que nos pasaron de verdad y que ahora haríamos distinto, o que al menos ya sabemos cómo resolver.

**Las credenciales del lab se vencen solas.** Duran unas horas. Cuando se vencen, el pipeline no puede desplegar y parece que se rompió la infra. No hay que resetear el lab: se pierde la cuenta. Hay que volver a entrar y actualizar los secretos de GitHub. El procedimiento está en `docs/runbooks/credenciales-learner-lab.md`.

**Una política de limpieza nos borró imágenes en uso.** Docker publicaba cada imagen como un índice OCI que apunta a manifiestos sin tag (la imagen y la attestation). La política de ECR borra lo que no tiene tag después de un día, y ECS fija el digest del manifiesto: al subir las tareas falló con `CannotPullContainerError` y el ALB dio 503. Lo arreglamos construyendo con `--provenance=false`, para que el tag apunte directo a la imagen. Aprendimos que las políticas de ciclo de vida y el formato del artefacto interactúan.

**No todo hallazgo HIGH se puede arreglar en el momento.** En la imagen de `carts` (`python:3.12-slim`) aparecieron HIGH en `util-linux` que Debian todavía no corrigió: no hay versión para instalar. Bajar el umbral para que el pipeline pase hubiera sido más fácil y estaba mal. Dejamos escrita la excepción (EXC-002) y todo HIGH o CRITICAL con parche sigue frenando el build. En `catalog` el problema sí tenía arreglo: cambiamos el driver de SQLite por uno en Go puro y la imagen pasó a `distroless/static`, que no trae `libssl` ni `libc`.

**Una prueba que pasa no siempre prueba algo.** Para mostrar que Gitleaks frena un secreto usamos primero la clave de ejemplo de la documentación de AWS, y el pipeline pasó en verde: Gitleaks ignora de fábrica las claves que terminan en `EXAMPLE`. Con una clave inventada falló como esperábamos. Además, el job revisa todas las ramas del repositorio, así que la rama de prueba frenó también el pipeline de `main` hasta que la borramos.

**Newman le pegaba a la versión vieja.** Después de inicializar la base, ECS cambia las tareas de a poco. Si las pruebas salen enseguida, pegan contra las tareas anteriores y fallan sin que el código nuevo tenga la culpa. Hay que esperar a que los seis servicios queden estables.

**Volver atrás no es solo “ECS se arregla solo”.** Si la versión nueva ni arranca, ECS vuelve a la anterior. El parámetro `/tero/<env>/image_tag` sigue con el SHA malo, y el próximo apply lo vuelve a desplegar. El rollback a mano es primero guardar el SHA anterior en SSM y después correr el workflow de Terraform, que lee ese parámetro y despliega esa versión. Está en `docs/runbooks/rollback.md`.

**También aprobamos Test a mano, por costo.** La letra pide aprobación manual en prod y quality gates entre ambientes. El gate es Newman en dev: si falla, no se promueve. Agregamos un revisor en `test` porque levantar ese ambiente en el Learner Lab cuesta lo mismo que dev.

**Cloud Map no está permitido en el lab.** El apply del #31 falló: el Learner Lab no deja usar Cloud Map. Pasamos a un balanceador interno (ADR-005). Antes de elegir un servicio de AWS hay que fijarse si el lab lo permite.

**Una dependencia nueva rompió carts el mismo día.** Salió `opentelemetry-api` 1.46.0 y se instaló sola. Las tareas no arrancaron, el circuit breaker volvió a la versión anterior y el pipeline no promovió. Fijamos las dependencias y el deploy ahora comprueba que los seis servicios corren el SHA nuevo (#38).

**El carrito no se llama igual en todos lados.** La carpeta es `src/cart` y en AWS el repositorio y el servicio se llaman `carts`. Más de una vez buscamos el nombre que no era.

**Semgrep no solo mira el código de la tienda.** También mira los workflows. Pasar los secretos de AWS con `secrets: inherit`, o meter el nombre del ambiente directo en un script, lo toma como un problema y falla el build. Hubo que declarar los tres secretos y guardar el ambiente en una variable.
