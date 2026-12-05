# Excepciones DevSecOps (DSO)

## EXC-001 — Hallazgos de Gitleaks en historial inicial

### Contexto

El commit inicial (`56fd8cb`) incluyó credenciales de desarrollo que ya fueron removidas en
commits posteriores. Como esas cadenas siguen presentes en el historial git, Gitleaks puede
detectarlas al escanear todo el repositorio.

### Decisión

Se acepta una excepción acotada para esos hallazgos históricos y se documenta en
`.gitleaksignore`. La excepción aplica solo al material legado del commit inicial y no habilita
ignorar hallazgos nuevos.

### Justificación

- Reescribir historial no aporta valor funcional para la entrega actual.
- Los secretos vigentes no se almacenan en el repositorio.
- Los valores sensibles operativos se gestionan en AWS SSM Parameter Store.

### Controles compensatorios

- Gitleaks se mantiene activo en CI para bloquear nuevos secretos.
- Cualquier fingerprint nuevo debe tratarse como incidente y corregirse en código.
- Revisión manual en PR para cambios de `docker-compose`, `.env`, Terraform y workflows.

### Implementación en pipeline

El workflow `security-ci.yml` ejecuta en cada PR/push a `main`:

- `gitleaks` para detección de secretos expuestos.
- `trivy` en modo filesystem para SCA de dependencias.
- `semgrep` para SAST sobre código de aplicación e infraestructura.

Los tres jobs fallan el pipeline cuando detectan hallazgos según su criterio configurado.

### Alcance IaC

Para cumplir con IaC por ambiente, el repositorio versiona `infra/envs/*.tfvars` solo con
parámetros no sensibles. Los secretos quedan fuera de esos archivos y se referencian desde SSM.

## EXC-002 — Paquetes del sistema sin versión corregida

### Contexto

El escaneo de imagen (`trivy image` en CI y el escaneo de ECR al publicar) mira también el sistema operativo de la base. En Debian 13 hay CVE HIGH marcados como `affected` para los que no hay una versión corregida.

El caso concreto: al publicar `20e5e31`, ECR informó 4 HIGH en `util-linux 2.41.5-0+deb13u1` de la imagen de `carts` (`python:3.12-slim`): CVE-2026-78408, CVE-2026-78409, CVE-2026-78410 y CVE-2026-76642.

**Historia:** antes, `catalog` usaba `gcr.io/distroless/base-debian12`, con `libssl3 3.0.20-1~deb12u2` (CVE-2026-84782 en `.trivyignore`). ECR encontró en esa misma base 1 CRITICAL y 7 HIGH en `libssl3`, y 1 HIGH en `libc6`. Ese caso se **remedió**: `catalog` cambió el driver de SQLite por uno en Go puro (`github.com/glebarez/sqlite`), compila con `CGO_ENABLED=0` y usa `distroless/static-debian12`, igual que `orders`. Esa base no trae libc ni libssl. `.trivyignore` quedó sin CVE.

### Decisión

Los hallazgos sin versión corregida no bloquean la publicación: el job usa `--ignore-unfixed`. Cualquier HIGH o CRITICAL con parche falla el job y la imagen no se publica.

### Justificación

- No hay una versión corregida de `util-linux` para instalar. El caso de `libssl3` en distroless ya no aplica: `catalog` pasó a `static-debian12`.
- El gate sigue bloqueando todo HIGH o CRITICAL que sí tenga versión corregida y se pueda aplicar.
- `util-linux` es un paquete esencial de Debian: no se puede quitar de la imagen. La app de `carts` no usa sus herramientas y el contenedor corre como usuario no-root (`cart`).

### Controles compensatorios

- El escaneo corre después del `docker build` y antes de cualquier publicación.
- Cuando el aviso pase a tener versión corregida en la imagen, el pipeline vuelve a fallar hasta actualizar la base.
- El Dockerfile de `carts` corre `apt-get upgrade` en cada build: cuando Debian publique el arreglo, la próxima imagen lo trae.
- ECR escanea cada imagen al publicarla y la Lambda de alertas (SRV-1, ADR-006) manda un mail por cada HIGH o CRITICAL. Así nos enteramos de hallazgos nuevos aunque Trivy los deje pasar.
