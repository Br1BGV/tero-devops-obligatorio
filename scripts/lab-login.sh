#!/usr/bin/env bash
# Actualiza las credenciales del Learner Lab y las verifica.
# Uso: lab-login            -> solo credenciales locales
#      lab-login --github   -> además actualiza los GitHub Secrets del repo
set -euo pipefail
echo "Pegá el bloque de AWS Details (con [default]) y después Ctrl+D:"
cat > ~/.aws/credentials
chmod 600 ~/.aws/credentials
aws sts get-caller-identity --query Account --output text | sed 's/^/Cuenta OK: /'
if [[ "${1:-}" == "--github" ]]; then
  for k in aws_access_key_id aws_secret_access_key aws_session_token; do
    gh secret set "${k^^}" --body "$(aws configure get $k)" --repo Br1BGV/tero-devops-obligatorio
  done
  echo "GitHub Secrets actualizados."
fi
