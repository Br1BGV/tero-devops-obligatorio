import json
import time
from datetime import datetime, timezone

from fastapi import FastAPI, Request
from prometheus_fastapi_instrumentator import Instrumentator
from app.config import settings
from app.router import router

app = FastAPI(title="Cart Service")


@app.middleware("http")
async def log_request(request: Request, call_next):
    if request.url.path in ("/health", "/metrics"):
        return await call_next(request)
    started = time.perf_counter()
    response = await call_next(request)
    print(json.dumps({
        "time": datetime.now(timezone.utc).isoformat(),
        "level": "info",
        "service": "carts",
        "message": "request",
        "method": request.method,
        "path": request.url.path,
        "status": response.status_code,
        "latency_ms": int((time.perf_counter() - started) * 1000),
    }), flush=True)
    return response


@app.on_event("startup")
def startup():
    if settings.cart_persistence_provider == "postgres":
        from app.postgres_service import PostgresCartService
        app.state.cart_service = PostgresCartService()
    else:
        from app.service import InMemoryCartService
        app.state.cart_service = InMemoryCartService()


@app.get("/topology")
def topology():
    return {"provider": settings.cart_persistence_provider}


@app.get("/health")
def health():
    return {"status": "UP"}


app.include_router(router)
Instrumentator().instrument(app).expose(app, endpoint="/metrics")
