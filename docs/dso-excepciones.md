# Excepciones DevSecOps (DSO)

## EXC-001 — Credenciales en el historial inicial (cerrada)

### Contexto

El commit inicial del repositorio (`56fd8cb`) traía contraseñas de desarrollo escritas en
`docker-compose.yml` y en el README. SEC-1 las sacó: hoy salen de un `.env` que no se versiona
y, en AWS, de Secrets Manager (ADR-004). Siguen en el historial de git.

### Decisión

No reescribir el historial. Al integrar Gitleaks en CI sobre todo el historial (DSO-1), no
reportó esos valores: son contraseñas simples que sus reglas no clasifican como secretos. Por
eso no hizo falta ninguna entrada en `.gitleaksignore`, que queda sin excepciones.

### Justificación

- Esas contraseñas no se usan en ningún ambiente: en AWS las credenciales de RDS las genera y
  rota AWS, y las del admin las genera Terraform.
- Reescribir el historial rompería las referencias de los PRs y no protege nada que siga vigente.

### Controles compensatorios

- Gitleaks corre en cada PR y en cada push a `main`, sobre todas las ramas y todo el historial,
  y falla el build ante cualquier hallazgo (ADR-010). Se probó con un PR que agregaba una clave
  de AWS falsa: el job falló y la imagen no se publicó.
- Un falso positivo nuevo se agrega a `.gitleaksignore` con su fingerprint y una justificación.
- La revisión de cada PR mira los cambios en `docker-compose.yml`, `.env.example`, Terraform y
  los workflows.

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
