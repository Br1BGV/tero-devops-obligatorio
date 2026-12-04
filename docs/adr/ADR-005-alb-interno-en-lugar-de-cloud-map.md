# ADR-005: ALB interno para la comunicación entre microservicios

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Tarjetas:** IAC-3, IAC-8

## Contexto

En `docker-compose.yml` los servicios se encuentran por nombre: la ui llama a
`http://catalog:8080`, checkout llama a `http://orders:8080`. En ECS cada tarea tiene una IP
privada que cambia en cada despliegue, así que hace falta otra forma de encontrarlas.

El diseño original del PR #31 usaba **AWS Cloud Map** (un DNS privado `tero-<env>.local`). El
primer apply en dev falló con:

```
AccessDeniedException: User: arn:aws:sts::653081778998:assumed-role/voclabs/... is not
authorized to perform: servicediscovery:CreatePrivateDnsNamespace
```

El Learner Lab no permite usar Cloud Map. Por lo mismo, tampoco se puede usar ECS Service
Connect, que se apoya en Cloud Map.

## Decisión

Agregar un **Application Load Balancer interno** por ambiente (`tero-<env>-internal`), con un
listener por cada servicio que llaman los demás:

| Servicio | Puerto en el ALB interno | Lo llaman |
|---|---|---|
| catalog | 9001 | ui |
| carts | 9002 | ui |
| checkout | 9003 | ui |
| orders | 9004 | ui, checkout |

- Las variables de entorno siguen siendo las de `docker-compose.yml`; solo cambia la URL
  (`http://<dns del ALB interno>:9001`). La aplicación no cambia.
- El ALB es `internal = true`: su DNS resuelve a IPs privadas y no se alcanza desde internet.
- Su security group (`internal-alb-sg`) acepta 9001-9004 solo desde la VPC, y `ecs-sg` acepta el
  8080 desde ese security group.
- Cada servicio tiene su target group con health check en `/health`, igual que ui y admin.

## Alternativas descartadas

- **Cloud Map / Service Connect:** no permitidos en el Learner Lab.
- **Los seis contenedores en una sola tarea**, hablando por `localhost`: más barato, pero se
  pierde la separación por servicio (un servicio que falla reinicia todos) y el escalado
  independiente.
- **Rutas en el ALB público:** expondría catalog, carts, checkout y orders a internet. Además,
  como las tareas tienen IP pública (ADR-003), el tráfico al ALB público sale por el Internet
  Gateway y no se puede limitar por security group.
- **Route 53 con zona privada y registros a mano:** las IPs de las tareas cambian en cada
  despliegue; habría que actualizarlos con una automatización propia.

## Consecuencias

- Health checks y balanceo entre réplicas también para los servicios internos. En prod, con
  `service_desired_count = 2`, el ALB reparte entre las dos tareas.
- Un salto de red más en cada llamada interna (latencia de pocos milisegundos).
- Costo: un ALB más por ambiente, unos USD 0,55 por día más el uso.
- Los cuatro servicios internos quedan con health check del ALB: catalog y carts aparecen como no
  sanos hasta que corre `scripts/db-init.sh`, igual que antes.
