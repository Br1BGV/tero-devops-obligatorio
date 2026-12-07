# ADR-001: Estrategia de ramas: GitHub Flow

- **Estado:** Aceptado
- **Tarjetas:** GIT-1, GIT-2

## Contexto

La letra pide una estrategia de ramificación definida y justificada, PRs con revisión entre
integrantes y que nada llegue a `main` sin la aprobación de alguien distinto al autor. El equipo
es de dos personas, trabaja en paralelo durante pocas semanas y hay un solo producto con una
sola versión viva. Tero partía sin pruebas automatizadas.

## Decisión

**GitHub Flow:** una sola rama de larga vida, `main`, siempre desplegable. Cada cambio nace en una
rama corta (`feature/`, `fix/` o `docs/`), entra por Pull Request con revisión del otro integrante
y la rama se borra al mergear.

- `main` protegida: sin push directo, PR obligatorio, una aprobación de alguien distinto al autor y
  los checks de CI en verde. Sin excepciones para administradores.
- El merge a `main` es el que dispara la publicación de la imagen y el despliegue (ADR-008).

El detalle, con la convención de nombres y la relación con el pipeline, está en
[docs/estrategia-ramificacion.md](../estrategia-ramificacion.md).

## Alternativas descartadas

- **Git Flow** (`develop`, `release/*`, `hotfix/*`): resuelve mantener varias versiones en
  producción y releases con fecha. Tero no tiene ese problema, y con dos personas los merges
  cruzados entre `develop` y `main` serían ceremonia sin control real.
- **Trunk-Based con feature flags:** integra más rápido, pero necesita feature flags y una suite de
  pruebas madura para que trabajo incompleto conviva en `main`. Tero partía de cero pruebas.

## Consecuencias

- Cada cambio queda documentado en un PR con su revisión: es la evidencia de colaboración que pide
  la letra.
- Un cambio chico espera la revisión del otro integrante. Con dos personas, si uno no está, el otro
  no puede mergear: lo aceptamos a cambio del control.
- Como `main` se despliega en cada merge, una rama larga sin integrar es un riesgo. Las tareas del
  tablero se cortaron para que cada una sea un PR chico.
