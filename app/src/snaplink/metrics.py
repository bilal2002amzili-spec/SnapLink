"""Métriques Prometheus et journal des requêtes."""

import logging
from time import perf_counter

from prometheus_client import Counter, Histogram
from starlette.types import ASGIApp, Message, Receive, Scope, Send

REQUESTS = Counter(
    "snaplink_http_requests_total", "Requêtes HTTP", ["method", "route", "status"]
)
ERRORS = Counter(
    "snaplink_http_errors_total", "Réponses HTTP 5xx", ["method", "route"]
)
LATENCY = Histogram(
    "snaplink_http_request_duration_seconds",
    "Durée des requêtes HTTP",
    ["method", "route"],
    # 0.3 correspond à l'objectif de 300 ms du cahier des charges.
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.2, 0.3, 0.5, 1, 2.5, 5),
)
METHODS = {"GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"}

logger = logging.getLogger("snaplink.access")


class MetricsMiddleware:
    def __init__(self, app: ASGIApp) -> None:
        self.app = app

    async def __call__(self, scope: Scope, receive: Receive, send: Send) -> None:
        if scope["type"] != "http":
            await self.app(scope, receive, send)
            return

        status = 500  # conservé si l'application lève une exception
        start = perf_counter()

        async def send_and_keep_status(message: Message) -> None:
            nonlocal status
            if message["type"] == "http.response.start":
                status = message["status"]
            await send(message)

        try:
            await self.app(scope, receive, send_and_keep_status)
        finally:
            duration = perf_counter() - start
            method = scope["method"] if scope["method"] in METHODS else "OTHER"
            # Le modèle de route (/{code}) évite une série Prometheus par lien.
            route = getattr(scope.get("route"), "path", "unmatched")

            REQUESTS.labels(method, route, status).inc()
            LATENCY.labels(method, route).observe(duration)
            if status >= 500:
                ERRORS.labels(method, route).inc()

            logger.log(
                logging.ERROR if status >= 500 else logging.INFO,
                "request",
                extra={
                    "data": {
                        "method": scope["method"],
                        "path": scope["path"],
                        "route": route,
                        "status": status,
                        "duration_ms": round(duration * 1000, 2),
                    }
                },
            )
