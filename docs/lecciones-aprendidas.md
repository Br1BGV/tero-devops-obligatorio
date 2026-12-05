# Lecciones aprendidas

Cosas que nos pasaron de verdad y que ahora haríamos distinto, o que al menos ya sabemos cómo resolver.

**Las credenciales del lab se vencen solas.** Duran unas horas. Cuando se vencen, el pipeline no puede desplegar y parece que se rompió la infra. No hay que resetear el lab: se pierde la cuenta. Hay que volver a entrar y actualizar los secretos de GitHub. El procedimiento está en `docs/runbooks/credenciales-learner-lab.md`.

**Publicar la imagen no alcanza para que ECR la mire.** Docker, al armar la imagen, le agrega una attestation. El escaneo básico de ECR no abre eso y la imagen queda sin escanear. En el job que publica tuvimos que construir con `--provenance=false`. En un pull request el job de publicar se saltea a propósito: la imagen recién se sube cuando el cambio entra a `main`.

**No todo hallazgo HIGH se puede arreglar en el momento.** En las imágenes distroless no hay `apt`, así que no se puede instalar el parche adentro. Bajar el umbral para que el pipeline pase hubiera sido más fácil y estaba mal. Dejamos escrita la excepción y el resto de los HIGH y CRITICAL con parche sigue frenando el build.

**Newman le pegaba a la versión vieja.** Después de inicializar la base, ECS cambia las tareas de a poco. Si las pruebas salen enseguida, pegan contra las tareas anteriores y fallan sin que el código nuevo tenga la culpa. Hay que esperar a que los seis servicios queden estables.

**Volver atrás no es solo “ECS se arregla solo”.** Si la versión nueva ni arranca, ECS vuelve a la anterior. Pero Terraform y el parámetro `/tero/<env>/image_tag` siguen apuntando al SHA malo, y el próximo apply lo vuelve a desplegar. El rollback a mano tiene que desplegar el SHA anterior y recién después actualizar ese parámetro. Está en `docs/runbooks/rollback.md`.

**Test también lo frenamos a mano, y no es lo que pide la letra.** La letra pide aprobación manual solo en prod. Test igual crea base, Redis, ECS y balanceadores, y en el lab eso se paga. Por eso alguien tiene que aprobar el ambiente `test` antes de crearlo. Lo que decide si la versión está bien es Newman en dev, no ese clic.

**El carrito no se llama igual en todos lados.** La carpeta es `src/cart` y en AWS el repositorio y el servicio se llaman `carts`. Más de una vez buscamos el nombre que no era.

**Semgrep no solo mira el código de la tienda.** También mira los workflows. Pasar los secretos de AWS con `secrets: inherit`, o meter el nombre del ambiente directo en un script, lo toma como un problema y falla el build. Hubo que declarar los tres secretos y guardar el ambiente en una variable.
