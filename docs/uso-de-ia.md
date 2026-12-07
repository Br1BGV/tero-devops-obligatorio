# Uso de IA generativa

Usamos dos asistentes como ayuda para hacer el obligatorio: Cursor, dentro del editor, y Claude (Anthropic), en conversación. No reemplazó las decisiones del equipo. Lo que está en el repositorio lo revisamos nosotros y nos hacemos cargo.

## Para qué la usamos

- Armar código: workflows de GitHub Actions, Dockerfiles, Terraform, el test de Newman y cambios chicos en los servicios (por ejemplo los logs en JSON).
- Redactar documentación: runbooks, el informe de hallazgos, los diagramas y parte de los ADR. La decisión de cada ADR la tomamos nosotros. El texto lo leímos antes de dejarlo.
- Entender errores: cuando Semgrep, Trivy o el deploy fallaban, le pedimos que explique el log y proponga el arreglo.
- Diseñar y revisar con Claude: los módulos de Terraform, los PRs antes de pedir la revisión, los runbooks, los diagramas y el informe. También lo usamos para contrastar la entrega con la letra y el plan de trabajo antes de armarla.
- Dejar los textos más claros. Esta declaración y las lecciones aprendidas también salieron de ahí, y las reescribimos para que se lean como las escribimos nosotros.

## Qué revisamos antes de dejarlo

No todo lo que devuelve está bien. Nos pasó que un script no corría, que Semgrep rechazaba el workflow, o que una explicación no coincidía con lo que hace AWS. Antes de mergear, el cambio tiene que pasar el pipeline o lo probamos en local.

No le pasamos contraseñas, el `.env` ni las credenciales del lab. Esas quedan en GitHub Secrets y en AWS.

Si el asistente proponía bajar un control para que el build pase (por ejemplo ignorar todos los CVE, o publicar sin escanear), no lo aceptamos. Las excepciones que quedaron están escritas en `docs/dso-excepciones.md` y son casos puntuales.
