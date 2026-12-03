# Runbook: credenciales del AWS Learner Lab

Cómo obtener y renovar las credenciales de AWS que usan Terraform en la máquina de trabajo y el pipeline de GitHub Actions.

## Contexto

- Cuenta del proyecto: `653081778998`, región `us-east-1`.
- Las credenciales del Learner Lab son **temporales**: se generan con *Start Lab* y vencen al terminar la sesión (4 horas como máximo). La cuenta y los recursos no cambian entre sesiones; solo cambian las credenciales.
- Se usan en dos lugares:
  - **Máquina de trabajo:** en `~/.aws/credentials`, fuera del repositorio.
  - **GitHub Actions:** como secrets del repositorio `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` y `AWS_SESSION_TOKEN`. Los usan los jobs `plan` y `apply` de `terraform.yml` y el job `Publicar` de `ci.yml`.
- Las tareas de ECS no usan estas credenciales: toman sus permisos de `LabRole`.

## Procedimiento en cada sesión

1. En AWS Academy: **Start Lab** y esperar que el indicador junto a *AWS* quede en verde.
2. **AWS Details → AWS CLI: Show** y copiar el bloque completo, incluida la línea `[default]`.
3. En la máquina de trabajo:
   ```bash
   lab-login --github
   ```
   Pegar el bloque y cerrar con `Ctrl+D`. El script guarda las credenciales en `~/.aws/credentials`, verifica la cuenta y actualiza los tres secrets del repositorio.
4. Si un pipeline falló por credenciales vencidas, relanzarlo desde GitHub: **Actions → la ejecución fallida → Re-run jobs**, o **Run workflow** en el workflow *Terraform*.

## Instalación del script

El script está versionado en `scripts/lab-login.sh`. No contiene secretos: solo escribe lo que se pega.

```bash
mkdir -p ~/bin
cp scripts/lab-login.sh ~/bin/lab-login
chmod +x ~/bin/lab-login
# ~/bin tiene que estar en el PATH (en ~/.bashrc: export PATH="$HOME/bin:$PATH")
```

Requiere AWS CLI v2 y, para `--github`, GitHub CLI autenticado (`gh auth login`) con permiso sobre el repositorio.

## Síntomas y soluciones

| Síntoma | Causa | Solución |
|---|---|---|
| `ExpiredToken` o `InvalidClientTokenId` | Credenciales vencidas | Repetir el procedimiento |
| Paso *Credenciales del Learner Lab* en rojo en el pipeline | Secrets vencidos en GitHub | `lab-login --github` y *Re-run jobs* |
| `SignatureDoesNotMatch` con *Signature expired* | El reloj de la máquina está atrasado (pasa con VMs suspendidas) | `sudo timedatectl set-ntp true` y verificar con `date` |
| *Start Lab* responde *account is still in cleanup* | Se ejecutó *Reset* en el lab | Esperar unos minutos. El reset borra todos los recursos: reconstruir con `infra/bootstrap/create-state-bucket.sh` y `terraform apply` (ver `infra/README.md`) |

## Reglas

- Nunca pegar las credenciales en chats, issues, PRs ni archivos del repositorio.
- Nunca commitear `~/.aws/credentials` ni archivos `.env` con valores reales.
- No usar el botón **Reset** del lab: borra toda la infraestructura (no el presupuesto).

## Limitación conocida

En una cuenta productiva, GitHub Actions se autenticaría con OIDC, sin guardar credenciales en secrets. El Learner Lab no permite crear el rol de IAM necesario, por eso se usan credenciales temporales renovadas a mano.
