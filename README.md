# Tero - Aplicación de ejemplo

Tero es una tienda en línea basada en microservicios. Permite explorar un catálogo de productos por categoría, gestionar un carrito de compras, realizar el checkout y consultar órdenes. Incluye un panel de administración para gestionar productos y ver órdenes.

> Los nombres técnicos (servicios `catalog`, `carts`, `orders`, `checkout`, variables `RETAIL_*`, usuario de base de datos `retail_user`) se mantienen tal como los dejó el equipo de desarrollo original.

## Requisitos previos

- [Docker](https://docs.docker.com/get-docker/) 24+
- [Docker Compose](https://docs.docker.com/compose/install/) v2.20+



## Inicio rápido

Antes del primer arranque hay que crear el archivo de variables de entorno a partir de la
plantilla y completar los valores. El `.env` no se versiona: cada integrante usa el suyo.

```bash
cp .env.example .env
# completar POSTGRES_PASSWORD, ADMIN_USERNAME, ADMIN_PASSWORD y ADMIN_JWT_SECRET
docker compose up --build
```

Si falta alguna variable obligatoria, `docker compose` aborta indicando cuál.

## Seguridad de secretos (DSO / IaC)

- El informe de hallazgos, remediaciones y excepciones está en `docs/dso-informe-hallazgos.md`.
  El detalle de cada excepción aceptada está en `docs/dso-excepciones.md`.
- El pipeline de seguridad (`.github/workflows/security-ci.yml`) ejecuta Gitleaks, Trivy
  filesystem y Semgrep en PR/push a `main`.
- El job de CI «Calidad y SAST» es el quality gate de análisis estático. Semgrep corre con
  `p/ci` y `p/security-audit`, y el umbral es 0 hallazgos: si aparece uno, el pipeline falla.
- Los archivos `infra/envs/*.tfvars` se versionan para parametrizar ambientes.
- Los valores sensibles no se guardan en `.tfvars`; se guardan en AWS Secrets Manager (ADR-004).


| Servicio | URL                                            |
| -------- | ---------------------------------------------- |
| Tienda   | [http://localhost:8080](http://localhost:8080) |
| Admin    | [http://localhost:8081](http://localhost:8081) |


Las credenciales del panel de administración son las que cada quien haya definido en su `.env`.

## Comandos útiles

```bash
# Detener los servicios
docker compose down

# Detener y eliminar volúmenes (resetear base de datos)
docker compose down -v

# Reconstruir un servicio específico
docker compose up --build <servicio>

# Ver logs de un servicio
docker compose logs -f <servicio>
```

## Interpretación de las pruebas

Newman contra el stack local recorrió catálogo, carrito, checkout y órdenes: 6 requests, 6 assertions y ninguna falló. El producto tomado del catálogo quedó en el carrito, el checkout sumó envío 10 y tax 5 al precio, y `orders` devolvió la orden con ese producto; un checkout inexistente respondió 404. El hallazgo es que la suite es corta: los tests del CI cubren la salud o una función puntual de cada servicio, y este flujo no prueba un carrito vacío, un submit sin checkout previo ni un fallo de `orders`. Conviene no tomar esta corrida como cobertura de la lógica de negocio; el siguiente caso útil es el submit sin update, que hoy no está assertado.

## Pruebas funcionales

Con el stack levantado (`docker compose up`), Newman recorre el flujo por la UI en el puerto 8080: toma un producto del catálogo, lo guarda en el carrito, arma el checkout, confirma la orden y la lee en orders. La segunda prueba pide un checkout que no existe y espera un 404.

```bash
npx --yes newman@6 run tests/newman/flujo-compra.postman_collection.json
```

---



## Arquitectura de microservicios

```
          ┌──────────────────────────────────────────────────┐
          │               Usuario / Navegador                │
          └────────────────────────┬─────────────────────────┘
                                   │ HTTP
          ┌────────────────────────▼─────────────────────────┐
          │                   UI  :8080                      │
          │            Node.js 22 / Express                  │
          └───────┬──────────┬──────────┬────────────┬───────┘
                  │          │          │            │  HTTP (proxy)
        ┌─────────▼────┐ ┌───▼─────┐ ┌──▼────────┐ ┌▼──────────┐
        │   Catalog    │ │  Cart   │ │ Checkout  │ │  Orders   │
        │    :8080     │ │  :8080  │ │  :8080    │ │  :8080    │
        │  Go / Gin    │ │ Python  │ │ NestJS/TS │ │ Go / Gin  │
        └──────┬───────┘ └────┬────┘ └─────┬─────┘ └─────┬─────┘
               │              │            │  HTTP        │
               │              │            └─────────────►│
               │              │     ┌───────────────┐     │
               │              │     │    Redis 7    │◄────┤
               │              │     └───────────────┘     │
               └──────────────┴───────────────────────────┘
                                          │
        ┌─────────────────────────────────▼──────────────────────┐
        │                      PostgreSQL 16                     │
        │          catalogdb     │    cartdb    │    orders      │
        └────────────────────────────────────────────────────────┘

          ┌──────────────────────────────────────────────────┐
          │                  Admin  :8081                    │
          │            Node.js 22 / Express                  │
          └────────────────────────┬─────────────────────────┘
                                   │ SQL directo
          ┌────────────────────────▼─────────────────────────┐
          │                  PostgreSQL 16                   │
          └──────────────────────────────────────────────────┘
```



### Flujo de comunicación


| Origen   | Destino    | Protocolo | Descripción                            |
| -------- | ---------- | --------- | -------------------------------------- |
| UI       | Catalog    | HTTP REST | Listar y consultar productos           |
| UI       | Cart       | HTTP REST | Agregar, quitar y consultar carrito    |
| UI       | Checkout   | HTTP REST | Iniciar y confirmar el proceso de pago |
| UI       | Orders     | HTTP REST | Consultar historial de órdenes         |
| Checkout | Orders     | HTTP REST | Crear orden al confirmar checkout      |
| Checkout | Redis      | TCP       | Persistencia de sesión de checkout     |
| Catalog  | PostgreSQL | TCP       | Base de datos `catalogdb`              |
| Cart     | PostgreSQL | TCP       | Base de datos `cartdb`                 |
| Orders   | PostgreSQL | TCP       | Base de datos `orders`                 |
| Admin    | PostgreSQL | TCP       | Acceso directo a todas las bases       |


---



## Tecnologías por servicio


| Servicio     | Lenguaje    | Framework     | Runtime      | Persistencia | Puerto externo |
| ------------ | ----------- | ------------- | ------------ | ------------ | -------------- |
| **ui**       | TypeScript  | Express       | Node.js 22   | —            | 8080           |
| **catalog**  | Go 1.24     | Gin + GORM    | Alpine Linux | PostgreSQL   | —              |
| **cart**     | Python 3.12 | FastAPI       | Python slim  | PostgreSQL   | —              |
| **checkout** | TypeScript  | NestJS        | Node.js 22   | Redis        | —              |
| **orders**   | Go 1.24     | Gin + GORM    | Alpine Linux | PostgreSQL   | —              |
| **admin**    | TypeScript  | Express       | Node.js 22   | PostgreSQL   | 8081           |
| **db**       | —           | PostgreSQL 16 | —            | —            | —              |
| **redis**    | —           | Redis 7       | Alpine Linux | —            | —              |




### Dependencias clave


| Servicio     | Dependencias destacadas                                         |
| ------------ | --------------------------------------------------------------- |
| **catalog**  | `gin-gonic/gin`, `gorm`, `go-gorm/postgres`, OpenTelemetry      |
| **cart**     | `FastAPI`, `Uvicorn`, `Pydantic`, `psycopg2`, Prometheus client |
| **checkout** | `NestJS`, `ioredis`, `class-validator`, OpenTelemetry           |
| **orders**   | `gin-gonic/gin`, `gorm`, `go-gorm/postgres`, Prometheus         |
| **ui**       | `express`, `http-proxy-middleware`                              |
| **admin**    | `express`, `pg`, `jsonwebtoken`, `cookie-parser`                |


---



## Variables de entorno



### UI


| Variable                       | Descripción               | Default                |
| ------------------------------ | ------------------------- | ---------------------- |
| `RETAIL_UI_ENDPOINTS_CATALOG`  | URL del servicio catalog  | `http://catalog:8080`  |
| `RETAIL_UI_ENDPOINTS_CARTS`    | URL del servicio cart     | `http://carts:8080`    |
| `RETAIL_UI_ENDPOINTS_CHECKOUT` | URL del servicio checkout | `http://checkout:8080` |
| `RETAIL_UI_ENDPOINTS_ORDERS`   | URL del servicio orders   | `http://orders:8080`   |




### Catalog / Orders / Cart


| Variable                              | Descripción           | Default                  |
| ------------------------------------- | --------------------- | ------------------------ |
| `RETAIL_CATALOG_PERSISTENCE_PROVIDER` | Tipo de persistencia  | `postgres`               |
| `RETAIL_CATALOG_PERSISTENCE_ENDPOINT` | Host:Puerto de la DB  | `db:5432`                |
| `POSTGRES_PASSWORD`                   | Contraseña PostgreSQL | sin default: obligatoria |




### Checkout


| Variable                                | Descripción             | Default              |
| --------------------------------------- | ----------------------- | -------------------- |
| `RETAIL_CHECKOUT_PERSISTENCE_PROVIDER`  | Tipo de persistencia    | `redis`              |
| `RETAIL_CHECKOUT_PERSISTENCE_REDIS_URL` | URL de Redis            | `redis://redis:6379` |
| `RETAIL_CHECKOUT_ENDPOINTS_ORDERS`      | URL del servicio orders | `http://orders:8080` |




### Admin


| Variable           | Descripción              | Default                  |
| ------------------ | ------------------------ | ------------------------ |
| `ADMIN_USERNAME`   | Usuario administrador    | sin default: obligatoria |
| `ADMIN_PASSWORD`   | Contraseña administrador | sin default: obligatoria |
| `ADMIN_JWT_SECRET` | Secreto para tokens JWT  | sin default: obligatoria |


---



## Documentación

- Decisiones de diseño (ADR): [docs/adr](docs/adr/README.md)
- Lecciones aprendidas: [docs/lecciones-aprendidas.md](docs/lecciones-aprendidas.md)
- Uso de IA generativa: [docs/uso-de-ia.md](docs/uso-de-ia.md)
- Diagramas y estrategia de ramas: [docs/diagramas.md](docs/diagramas.md), [docs/estrategia-ramificacion.md](docs/estrategia-ramificacion.md)

## Estructura del repositorio

```
app/
├── docker-compose.yml
├── init-db.sql
└── src/
    ├── catalog/        # Go - Catálogo de productos
    ├── cart/           # Python - Carrito de compras
    ├── checkout/       # TypeScript/NestJS - Proceso de pago
    ├── orders/         # Go - Gestión de órdenes
    ├── ui/             # TypeScript/Express - Frontend
    └── admin/          # TypeScript/Express - Panel de administración
```

