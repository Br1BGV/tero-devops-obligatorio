# Informe de hallazgos, remediaciones y excepciones (DSO-3)

Informe de los hallazgos de seguridad que frenaron el pipeline y de lo que se hizo con cada uno. El detalle de las excepciones aceptadas está en `docs/dso-excepciones.md`.

## Alcance

El análisis cubre los seis servicios (`ui`, `admin`, `checkout`, `catalog`, `orders` y `cart`).

| Control | Dónde corre | Qué bloquea |
| --- | --- | --- |
| Gitleaks 8.30.1 | `.github/workflows/security-ci.yml` y `.github/workflows/ci.yml` | Secretos en el repositorio |
| Trivy 0.77.0, modo filesystem | los mismos workflows | CVE HIGH o CRITICAL en dependencias |
| Semgrep 1.187.0 | los mismos workflows | Hallazgos de SAST con `--error` |
| Trivy 0.77.0, modo imagen | jobs de build y de publicación de `ci.yml`, después del `docker build` | CVE HIGH o CRITICAL con versión corregida, antes de publicar |

El gate de Trivy no se bajó. Un HIGH o CRITICAL con parche falla el job. Los que no tienen versión corregida no bloquean (`--ignore-unfixed`) y quedan justificados en EXC-002.

## Hallazgos y remediaciones

| Hallazgo | Dónde apareció | Qué se hizo |
| --- | --- | --- |
| CVE HIGH y CRITICAL en módulos de Go. El primer corrido marcó 29 en `catalog` y 21 en `orders`. | Trivy filesystem sobre `go.mod` | `catalog` y `orders` quedaron en Go `1.26.11` |
| CVE HIGH y CRITICAL en el lockfile de `checkout`. El primer corrido marcó 25, entre ellos `cross-spawn`. | Trivy filesystem sobre `yarn.lock` | `resolutions` en `src/checkout/package.json` (`body-parser` 2.4.0, `brace-expansion` 2.1.8, `cross-spawn` 7.1.2, `glob` 11.1.0, `js-yaml` 4.3.2, `lodash` 4.18.1, `minimatch` 10.2.6, `multer` 2.5.0, `path-to-regexp` 8.4.2, `proxy-addr` 2.0.8) |
| `npmMinimalAgeGate: 2880` con formato inválido para la regla `yarn-missing-minimal-age-gate` | Semgrep sobre `src/checkout/.yarnrc.yml` | El valor pasó a `"7d"` |
| `libcrypto3` y `libssl3` con CVE-2026-124709 (HIGH, parche `3.5.9-r2`). `npm` embebido de la imagen Node con 10 HIGH y 1 CRITICAL, entre ellos `cross-spawn` CVE-2026-137199 | Trivy imagen de `ui`, `admin` y `checkout` | La etapa final hace `apk upgrade` de esas librerías y borra `npm`, que no usa el proceso en runtime |
| `libzstd1` CVE-2026-124851 (HIGH, con parche) y Starlette 0.38.6 (CVE-2024-47874, CVE-2026-48818 y CVE-2026-54283, todos HIGH con parche) | Trivy imagen de `cart` | `apt-get upgrade` en la imagen final. FastAPI pasó a `0.165.0` y `prometheus-fastapi-instrumentator` a `8.1.0`, que instalan Starlette `1.10.0` |
| `orders` sin HIGH ni CRITICAL con parche en la imagen | Trivy imagen | Sin cambio de Dockerfile |
| busybox CVE-2026-140044 (HIGH, parche `1.37.0-r32`), publicado el 02/12/2026 en la base `node:22-alpine` | Trivy imagen de `ui`, `admin` y `checkout`: bloqueó todos los PR | La etapa final pasa a `apk upgrade --no-cache` de todos los paquetes, así toma cualquier parche ya publicado de Alpine y no solo los de OpenSSL |

El escaneo local de las seis imágenes, con los mismos flags del workflow, terminó en 0. `/health` de `cart` sigue respondiendo `{"status": "UP"}`.

## Excepciones justificadas

| ID | Hallazgo | Por qué no se remedia ahora | Control |
| --- | --- | --- | --- |
| EXC-001 | Gitleaks detecta credenciales de desarrollo del commit inicial `56fd8cb` | Esas cadenas ya no están en el árbol, pero siguen en el historial. Reescribirlo no aporta a la entrega. | `.gitleaksignore` cubre solo esos fingerprints. Un secreto nuevo sigue fallando el build. |
| EXC-002 | CVE HIGH de Debian 13 marcados `affected` y sin versión corregida. Además, CVE-2026-84782 en `libssl3` de `gcr.io/distroless/base-debian12` (`3.0.20-1~deb12u2`; el parche es `3.0.22-1~deb12u2`) | No hay paquete corregido que instalar, o la base distroless no tiene gestor de paquetes para aplicarlo. | `--ignore-unfixed` para los que no tienen parche. CVE-2026-84782 está en `.trivyignore`. Cualquier otro HIGH o CRITICAL con parche falla el job. Cuando la base incorpore el arreglo, el pipeline vuelve a fallar hasta actualizarla. |

La publicación a ECR corre en el job Publicar de `ci.yml`, solo al integrar a `main`. Ese job espera a que pasen build, tests, Semgrep, Gitleaks y Trivy filesystem, vuelve a construir la imagen, la escanea y recién entonces hace el push. El tag es el SHA del commit. No se publica `latest`. Un HIGH o CRITICAL con parche deja la imagen fuera del registry.
