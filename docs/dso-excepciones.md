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

El escaneo de imagen (`trivy image`) mira también el sistema operativo de la base. En Debian 13 hay CVE HIGH marcados como `affected` para los que Trivy no publica una versión corregida. En `gcr.io/distroless/base-debian12` el paquete `libssl3` sigue en `3.0.20-1~deb12u2` (CVE-2026-84782); el parche `3.0.22-1~deb12u2` existe en Debian, pero esa base no tiene gestor de paquetes para instalarlo.

### Decisión

Los hallazgos sin versión corregida no bloquean la publicación: el job usa `--ignore-unfixed`. CVE-2026-84782 se ignora en `.trivyignore` hasta que la base distroless lo incorpore. Cualquier otro HIGH o CRITICAL con parche falla el job y la imagen no se publica.

### Justificación

- No hay una versión de paquete que aplique el arreglo, o la base distroless todavía no la trae y no se puede instalar adentro.
- El gate sigue bloqueando todo HIGH o CRITICAL que sí tenga versión corregida y se pueda aplicar.

### Controles compensatorios

- El escaneo corre después del `docker build` y antes de cualquier publicación.
- Cuando el aviso pase a tener versión corregida en la imagen, el pipeline vuelve a fallar hasta actualizar la base.
