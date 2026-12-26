"""Lo que cada quien guarda para después y los avisos que recibe."""

import re
from datetime import datetime

from fastapi import APIRouter
from pydantic import BaseModel, ConfigDict
from sqlalchemy import delete, func, select, update
from sqlalchemy.dialects.postgresql import insert

from .base import Base
from .cuentas import Persona
from .errores import Falla, no_esta
from .modelos import Auto, Aviso, Ciudad, Guardado, Hotel

MAX_GUARDADOS = 200
rutas = APIRouter(tags=["Guardados y avisos"])


class AvisoVisto(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    texto: str
    creado: datetime
    leido: bool


@rutas.get("/guardados")
def guardados(base: Base, cuenta: Persona) -> list[str]:
    return list(base.scalars(select(Guardado.clave).where(Guardado.cuenta_id == cuenta.id).order_by(Guardado.cuando.desc())))


@rutas.put("/guardados/{clave}", status_code=204)
def guardar(clave: str, base: Base, cuenta: Persona) -> None:
    m = re.fullmatch(r"(?:(hotel|auto):(\d{1,9})|ciudad:([A-Z]{3}))", clave)
    if not m:
        raise Falla(422, "clave", "Solo se guardan hoteles, autos y ciudades.")
    fila = base.get(Ciudad, m[3]) if m[3] else base.get({"hotel": Hotel, "auto": Auto}[m[1]], int(m[2]))
    if fila is None:
        raise no_esta("lo que quieres guardar")
    if base.scalar(select(func.count()).where(Guardado.cuenta_id == cuenta.id)) >= MAX_GUARDADOS:
        raise Falla(409, "muchos", f"Puedes guardar hasta {MAX_GUARDADOS} cosas.")
    base.execute(insert(Guardado).values(cuenta_id=cuenta.id, clave=clave).on_conflict_do_nothing())
    base.commit()


@rutas.delete("/guardados/{clave}", status_code=204)
def soltar(clave: str, base: Base, cuenta: Persona) -> None:
    base.execute(delete(Guardado).where(Guardado.cuenta_id == cuenta.id, Guardado.clave == clave))
    base.commit()


@rutas.get("/avisos")
def avisos(base: Base, cuenta: Persona) -> list[AvisoVisto]:
    return base.scalars(select(Aviso).where(Aviso.cuenta_id == cuenta.id).order_by(Aviso.id.desc()).limit(50)).all()


@rutas.post("/avisos/leidos", status_code=204)
def marcar_leidos(base: Base, cuenta: Persona) -> None:
    base.execute(update(Aviso).where(Aviso.cuenta_id == cuenta.id, ~Aviso.leido).values(leido=True))
    base.commit()
