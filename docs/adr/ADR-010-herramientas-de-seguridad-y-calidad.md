# ADR-010: Herramientas de seguridad y calidad, y sus umbrales

- **Estado:** Aceptado
- **Tarjetas:** DSO-1, DSO-2, DSO-3, TEST-1, TEST-2

## Contexto

La letra pide, dentro del pipeline:

- análisis estático de código con umbrales que actúen como quality gate;
- SAST;
- SCA de dependencias con un gate ante vulnerabilidades CRITICAL o HIGH;
- escaneo de cada imagen antes de publicarla;
- un detector de secretos que falle el build;
- al menos un tipo de prueba funcional o de carga.

El auditor observó que no había pruebas, ni análisis de código ni de dependencias. Queríamos
herramientas que corran sin cuentas externas ni tokens, que sirvan para los tres lenguajes de
Tero (Go, Python y TypeScript) y que se puedan fijar a una versión.

## Decisión

| Control | Herramienta | Umbral |
| --- | --- | --- |
| Análisis estático y SAST | Semgrep 1.187.0, reglas `p/ci` y `p/security-audit` | 0 hallazgos |
| Secretos | Gitleaks 8.30.1, sobre todo el historial | Cualquier hallazgo falla el build |
| SCA (dependencias) | Trivy 0.77.0, modo filesystem | Cualquier CVE HIGH o CRITICAL, tenga parche o no |
| Imagen, antes de publicar | Trivy 0.77.0, modo imagen | CVE HIGH o CRITICAL **con parche disponible** |
| Imagen publicada | Escaneo de ECR (`scan_on_push`) + aviso por mail (ADR-006) | No bloquea: avisa |
| Pruebas funcionales | Newman, flujo de compra entre los servicios | Cualquier assertion que falle |

- Las herramientas corren desde imágenes o versiones fijas (Trivy y Gitleaks por digest), así
  el resultado no cambia porque salió una versión nueva de la herramienta.
- Las excepciones están en el repositorio, justificadas: `.gitleaksignore` (EXC-001) y
  `.trivyignore` (EXC-002, hoy sin CVE), con el detalle en `docs/dso-excepciones.md`.

### Por qué el SCA y el escaneo de imagen tienen umbrales distintos

- **Dependencias de la aplicación (SCA):** las elegimos nosotros. Si una tiene un HIGH sin parche,
  hay opciones: cambiar de versión, cambiar de librería o registrar una excepción explícita. El
  gate bloquea todo para obligar a tomar esa decisión. Es la lectura más estricta de la letra.
- **Paquetes del sistema de la imagen base:** vienen con la imagen (Debian, distroless). Si un CVE
  no tiene versión corregida, no hay nada que instalar. Bloquearlo dejaría el pipeline parado hasta
  que Debian publique el arreglo. Por eso se ignoran los que no tienen parche (`--ignore-unfixed`),
  con la excepción EXC-002 y el aviso de ECR como control compensatorio. Cuando aparece el parche,
  el gate vuelve a bloquear.

## Alternativas descartadas

- **SonarQube o SonarCloud:** dan métricas de calidad más completas (code smells, duplicación,
  cobertura), pero necesitan un servidor o una cuenta externa con token. Semgrep cubre análisis
  estático y SAST en una sola herramienta, sin cuenta.
- **Herramientas por lenguaje** (GoSec, Bandit, ESLint): una por lenguaje, cada una con su
  configuración y su formato de salida.
- **Snyk:** muy completo, pero necesita cuenta y token, y el plan gratuito tiene límites.
- **OWASP Dependency-Check:** lento y pensado sobre todo para Java.
- **Grype para las imágenes:** similar a Trivy. Usar Trivy para dependencias y para imágenes es
  una herramienta menos que aprender y mantener.
- **TruffleHog o git-secrets:** equivalentes a Gitleaks. Elegimos Gitleaks por su imagen oficial
  y su archivo de excepciones simple.
- **Pruebas de carga (k6, JMeter):** la letra pide un solo tipo. Las funcionales con Newman prueban
  la integración entre los servicios y sirven además como gate de despliegue (ADR-008).

## Consecuencias

- El análisis corre en cada PR: un hallazgo nuevo no llega a `main`.
- Con umbral 0 en Semgrep, cualquier hallazgo nuevo frena el PR. Para aceptarlo hay que marcarlo
  con `nosemgrep` y justificarlo en la revisión.
- Semgrep no mide cobertura ni duplicación. Mejora: sumar cobertura en los servicios con más lógica.
- Los resultados y las remediaciones están en `docs/dso-informe-hallazgos.md`.
- `security-ci.yml` repite Gitleaks, Trivy fs y Semgrep, que también corren en `ci.yml`. Quedó del
  primer pipeline y se puede unificar.
