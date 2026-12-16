"""Demo "orders" API used across all the labs.

Traces and metrics come from OpenTelemetry. The container starts the app with
`opentelemetry-instrument`, which instruments FastAPI automatically; the
custom spans and metrics below show how to add your own.
"""

import logging
import os
import random
import time

from fastapi import FastAPI, HTTPException
from opentelemetry import metrics, trace
from pydantic import BaseModel

APP_VERSION = os.getenv("APP_VERSION", "dev")

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
log = logging.getLogger("demo-app")

tracer = trace.get_tracer("demo-app")
meter = metrics.get_meter("demo-app")
orders_created = meter.create_counter("orders_created", unit="1", description="Orders placed")
order_value = meter.create_histogram("order_value", unit="USD", description="Value of placed orders")

app = FastAPI(title="demo-app", version=APP_VERSION)

ORDERS: dict[int, dict] = {}


class Order(BaseModel):
    item: str
    quantity: int = 1
    price: float = 9.99


@app.get("/")
def root():
    return {"service": "demo-app", "version": APP_VERSION}


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.post("/orders", status_code=201)
def create_order(order: Order):
    with tracer.start_as_current_span("validate-order") as span:
        span.set_attribute("order.item", order.item)
        span.set_attribute("order.quantity", order.quantity)
        if order.quantity <= 0:
            raise HTTPException(status_code=400, detail="quantity must be positive")
    with tracer.start_as_current_span("save-order"):
        time.sleep(random.uniform(0.01, 0.05))  # pretend database write
        order_id = len(ORDERS) + 1
        ORDERS[order_id] = order.model_dump()
    total = order.quantity * order.price
    orders_created.add(1, {"item": order.item})
    order_value.record(total, {"item": order.item})
    log.info("order created id=%s item=%s total=%.2f", order_id, order.item, total)
    return {"id": order_id, **ORDERS[order_id]}


@app.get("/orders/{order_id}")
def get_order(order_id: int):
    with tracer.start_as_current_span("lookup-order") as span:
        span.set_attribute("order.id", order_id)
        time.sleep(random.uniform(0.005, 0.02))
        if order_id not in ORDERS:
            raise HTTPException(status_code=404, detail="order not found")
        return {"id": order_id, **ORDERS[order_id]}


@app.get("/slow")
def slow():
    """Simulates a slow dependency, so there is latency to find in Jaeger."""
    delay = random.uniform(0.5, 2.0)
    with tracer.start_as_current_span("call-slow-dependency") as span:
        span.set_attribute("delay.seconds", delay)
        time.sleep(delay)
    return {"slept": round(delay, 2)}


@app.get("/error")
def error():
    """Always fails, so there are errors to alert and debug on."""
    log.error("simulated failure")
    raise HTTPException(status_code=500, detail="simulated failure")
