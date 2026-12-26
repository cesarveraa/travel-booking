import os
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from . import autos, catalogo, cuentas, errores, personal, reservas
from .base import Base, motor
from .ejemplos import CARGA, cargar
from .modelos import Tabla


@asynccontextmanager
async def _arranque(_: FastAPI):
    with motor().begin() as con:
        con.execute(text("SELECT pg_advisory_xact_lock(:n)"), {"n": CARGA})
        Tabla.metadata.create_all(con)
    cargar(ejemplos=os.environ.get("EJEMPLOS") == "1")
    yield
    motor().dispose()


app = FastAPI(title="Travel Booking", version="3.0.0", lifespan=_arranque)
errores.instalar(app)
# La sesión va en un encabezado y no en una cookie: una web ajena no puede usar la de nadie.
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"], max_age=3600)
for parte in (cuentas.rutas, catalogo.rutas, catalogo.admin, autos.rutas, reservas.rutas, personal.rutas):
    app.include_router(parte)


@app.get("/salud", tags=["Servidor"])
def salud(base: Base) -> dict[str, bool]:
    base.execute(text("SELECT 1"))
    return {"bien": True}
