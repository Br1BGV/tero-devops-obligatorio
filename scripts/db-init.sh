#!/usr/bin/env bash
# IAC-8: crea catalogdb, cartdb y cart_items en el RDS de un ambiente,
# con una tarea one-off de ECS dentro de la VPC (RDS no es accesible desde afuera).
# Uso: scripts/db-init.sh [dev|test|prod]   (por defecto: dev)
set -euo pipefail

ENV="${1:-dev}"
cd "$(dirname "$0")/../infra"

terraform init -input=false -reconfigure -backend-config="envs/${ENV}.backend.hcl" >/dev/null
CLUSTER="$(terraform output -raw ecs_cluster_name)"
TASK_DEF="$(terraform output -raw db_init_task_definition)"
SG="$(terraform output -raw ecs_security_group_id)"
SUBNETS="$(terraform output -json public_subnet_ids | tr -d '[]" \n')"

echo "Lanzando ${TASK_DEF} en el cluster ${CLUSTER}..."
TASK_ARN="$(aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$TASK_DEF" \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[${SUBNETS}],securityGroups=[${SG}],assignPublicIp=ENABLED}" \
  --query 'tasks[0].taskArn' --output text)"

echo "Esperando a que termine la tarea ${TASK_ARN##*/}..."
aws ecs wait tasks-stopped --cluster "$CLUSTER" --tasks "$TASK_ARN"

EXIT_CODE="$(aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$TASK_ARN" \
  --query 'tasks[0].containers[0].exitCode' --output text)"

if [ "$EXIT_CODE" != "0" ]; then
  REASON="$(aws ecs describe-tasks --cluster "$CLUSTER" --tasks "$TASK_ARN" \
    --query 'tasks[0].stoppedReason' --output text)"
  echo "db-init falló (exit ${EXIT_CODE}): ${REASON}" >&2
  echo "Logs en CloudWatch: /${CLUSTER}/db-init" >&2
  exit 1
fi

echo "Bases listas. Reiniciando catalog y carts para que se conecten a sus bases..."
for svc in catalog carts; do
  aws ecs update-service --cluster "$CLUSTER" --service "$svc" \
    --force-new-deployment --query 'service.serviceName' --output text
done
echo "Listo: seguí el despliegue en ECS > ${CLUSTER} > Services."
