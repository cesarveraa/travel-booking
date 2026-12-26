"""Autos que publica la gente, con sus fotos y sus alquileres."""

import io
import warnings
from datetime import date
from typing import Annotated
from uuid import uuid4

from fastapi import APIRouter, Request, Response
from fastapi.concurrency import run_in_threadpool
from PIL import Image, ImageOps, UnidentifiedImageError
from pydantic import BaseModel, Field, StringConstraints
from sqlalchemy import select
from sqlalchemy.orm import Session, joinedload, selectinload

from .base import Base, hoy
from .catalogo import Codigo
from .cuentas import Persona, Quiza
from .errores import Falla, no_esta
from .limite import HORA, Limite
from .modelos import Alquiler, Auto, Ciudad, Cuenta, Foto

MAX_FOTOS = 5
MAX_AUTOS = 20
MAX_BYTES = 6 * 1024 * 1024
MAX_PIXELES = 40_000_000
LADO = 1280

rutas = APIRouter(tags=["Autos"])
subidas = Limite(60, HORA)
cambios = Limite(60, HORA)
Linea = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=30)]


class AutoDatos(BaseModel):
    ciudad: Codigo
    marca: Linea
    modelo: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=40)]
    detalle: Annotated[str, StringConstraints(strip_whitespace=True, max_length=500)]
    plazas: Annotated[int, Field(ge=1, le=20)]
    dia: Annotated[int, Field(ge=1, le=2000)]
    disponible: bool = True


class AutoVista(AutoDatos):
    id: int
    dueno: str
    mio: bool
    fotos: list[str]


class Alquilado(BaseModel):
    codigo: str
    quien: str
    desde: date
    hasta: date
    total: int
    cancelado: bool


class MiAuto(AutoVista):
    alquileres: list[Alquilado]


class Periodo(BaseModel):
    desde: date
    hasta: date


class AutoCompleto(AutoVista):
    ocupado: list[Periodo]


def _datos(a: Auto, quien: int | None) -> dict:
    campos = {c: getattr(a, c) for c in AutoDatos.model_fields}
    return campos | {"id": a.id, "dueno": a.dueno.nombre, "mio": a.dueno_id == quien, "fotos": [f.id for f in a.fotos]}


CON_TODO = (joinedload(Auto.dueno), selectinload(Auto.fotos))


@rutas.get("/autos")
def buscar(
    base: Base, cuenta: Quiza, ciudad: Codigo | None = None, desde: date | None = None, hasta: date | None = None
) -> list[AutoVista]:
    """Los que se pueden alquilar; con fechas, solo los que están libres todos esos días."""
    consulta = select(Auto).where(Auto.disponible, ~Auto.retirado).options(*CON_TODO).order_by(Auto.dia, Auto.id)
    if ciudad:
        consulta = consulta.where(Auto.ciudad == ciudad)
    if desde and hasta:
        choca = (Alquiler.auto_id == Auto.id) & Alquiler.vigente & (Alquiler.desde < hasta) & (Alquiler.hasta > desde)
        consulta = consulta.where(~select(Alquiler).where(choca).exists())
    quien = cuenta.id if cuenta else None
    return [AutoVista(**_datos(a, quien)) for a in base.scalars(consulta.limit(200))]


@rutas.get("/autos/mios")
def mios(base: Base, cuenta: Persona) -> list[MiAuto]:
    autos = base.scalars(
        select(Auto).where(Auto.dueno_id == cuenta.id, ~Auto.retirado).options(*CON_TODO).order_by(Auto.id.desc())
    ).all()
    alquileres = base.scalars(
        select(Alquiler)
        .where(Alquiler.auto_id.in_([a.id for a in autos]))
        .options(joinedload(Alquiler.reserva))
        .order_by(Alquiler.desde.desc())
    ).all()
    nombres = _nombres(base, {q.reserva.cuenta_id for q in alquileres})
    return [
        MiAuto(
            **_datos(a, cuenta.id),
            alquileres=[
                Alquilado(
                    codigo=q.reserva.codigo,
                    quien=nombres[q.reserva.cuenta_id],
                    desde=q.desde,
                    hasta=q.hasta,
                    total=q.dia * (q.hasta - q.desde).days,
                    cancelado=not q.vigente,
                )
                for q in alquileres
                if q.auto_id == a.id
            ],
        )
        for a in autos
    ]


def _nombres(base: Session, ids: set[int]) -> dict[int, str]:
    return {c.id: c.nombre for c in base.scalars(select(Cuenta).where(Cuenta.id.in_(ids)))}


@rutas.get("/autos/{auto_id}")
def ver(auto_id: int, base: Base, cuenta: Quiza) -> AutoCompleto:
    auto = base.scalar(select(Auto).where(Auto.id == auto_id, ~Auto.retirado).options(*CON_TODO))
    if auto is None:
        raise no_esta("ese auto")
    ocupado = base.scalars(
        select(Alquiler).where(Alquiler.auto_id == auto_id, Alquiler.vigente, Alquiler.hasta > hoy()).order_by(Alquiler.desde)
    )
    periodos = [Periodo(desde=q.desde, hasta=q.hasta) for q in ocupado]
    return AutoCompleto(**_datos(auto, cuenta.id if cuenta else None), ocupado=periodos)


def _mio(base: Session, auto_id: int, cuenta_id: int) -> Auto:
    """El auto, bloqueado para que no se alquile mientras cambia."""
    auto = base.scalar(select(Auto).where(Auto.id == auto_id, ~Auto.retirado).with_for_update(key_share=True))
    if auto is None or auto.dueno_id != cuenta_id:
        raise no_esta("ese auto entre los tuyos")
    return auto


def _ciudad(base: Session, codigo: str) -> None:
    if base.get(Ciudad, codigo) is None:
        raise Falla(422, "ciudad", "Esa ciudad no está en el catálogo.")


@rutas.post("/autos", status_code=201)
def publicar(d: AutoDatos, base: Base, cuenta: Persona) -> AutoVista:
    cambios.usar(cuenta.id)
    _ciudad(base, d.ciudad)
    base.refresh(cuenta, with_for_update={"key_share": True})
    if len(base.scalars(select(Auto.id).where(Auto.dueno_id == cuenta.id, ~Auto.retirado)).all()) >= MAX_AUTOS:
        raise Falla(409, "muchos", f"Puedes tener hasta {MAX_AUTOS} autos publicados.")
    auto = Auto(**d.model_dump(), dueno_id=cuenta.id, retirado=False)
    base.add(auto)
    base.commit()
    return AutoVista(**_datos(auto, cuenta.id))


@rutas.put("/autos/{auto_id}")
def cambiar(auto_id: int, d: AutoDatos, base: Base, cuenta: Persona) -> AutoVista:
    """Los alquileres ya hechos conservan su precio."""
    cambios.usar(cuenta.id)
    auto = _mio(base, auto_id, cuenta.id)
    _ciudad(base, d.ciudad)
    if d.ciudad != auto.ciudad and _comprometido(base, auto_id):
        raise Falla(409, "pendiente", "Ese auto tiene alquileres por delante en su ciudad actual.")
    for campo, valor in d.model_dump().items():
        setattr(auto, campo, valor)
    base.commit()
    return AutoVista(**_datos(auto, cuenta.id))


def _comprometido(base: Session, auto_id: int) -> bool:
    pendiente = select(Alquiler.reserva_id).where(Alquiler.auto_id == auto_id, Alquiler.vigente, Alquiler.hasta > hoy())
    return base.scalar(pendiente.limit(1)) is not None


@rutas.delete("/autos/{auto_id}", status_code=204)
def retirar(auto_id: int, base: Base, cuenta: Persona) -> None:
    auto = _mio(base, auto_id, cuenta.id)
    if _comprometido(base, auto_id):
        raise Falla(409, "pendiente", "Ese auto tiene alquileres por delante. Márcalo como no disponible mientras tanto.")
    auto.retirado = True
    auto.fotos.clear()
    base.commit()


def achicar(datos: bytes) -> bytes:
    """Vuelve a guardar la foto como JPEG. De paso se pierde la ubicación que ponen los teléfonos."""
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            foto = Image.open(io.BytesIO(datos), formats=("JPEG", "PNG", "WEBP"))
            if foto.width * foto.height > MAX_PIXELES:
                raise Falla(413, "foto_grande", "La foto es demasiado grande.")
            foto = ImageOps.exif_transpose(foto).convert("RGB")
            foto.thumbnail((LADO, LADO))
    except (UnidentifiedImageError, OSError, SyntaxError, ValueError, Image.DecompressionBombWarning):
        raise Falla(422, "foto", "No se pudo leer la foto. Usa una imagen JPG, PNG o WebP.") from None
    salida = io.BytesIO()
    foto.save(salida, "JPEG", quality=80, optimize=True)
    return salida.getvalue()


@rutas.post(
    "/autos/{auto_id}/fotos",
    status_code=201,
    openapi_extra={"requestBody": {"content": {"image/*": {"schema": {"type": "string", "format": "binary"}}}}},
)
async def subir_foto(auto_id: int, pedido: Request, base: Base, cuenta: Persona) -> str:
    """La foto va tal cual en el cuerpo del pedido. Devuelve su identificador."""
    subidas.usar(cuenta.id)
    datos = bytearray()
    async for parte in pedido.stream():
        datos += parte
        if len(datos) > MAX_BYTES:
            raise Falla(413, "foto_grande", "La foto pesa demasiado. El máximo es 6 MB.")

    def guardar() -> str:
        jpeg = achicar(bytes(datos))
        auto = _mio(base, auto_id, cuenta.id)
        if len(auto.fotos) >= MAX_FOTOS:
            raise Falla(409, "muchas", f"Cada auto puede tener hasta {MAX_FOTOS} fotos.")
        foto = Foto(id=uuid4().hex, orden=max((f.orden for f in auto.fotos), default=0) + 1, jpeg=jpeg)
        auto.fotos.append(foto)
        base.commit()
        return foto.id

    return await run_in_threadpool(guardar)


@rutas.delete("/autos/{auto_id}/fotos/{foto_id}", status_code=204)
def quitar_foto(auto_id: int, foto_id: str, base: Base, cuenta: Persona) -> None:
    auto = _mio(base, auto_id, cuenta.id)
    foto = next((f for f in auto.fotos if f.id == foto_id), None)
    if foto is None:
        raise no_esta("esa foto")
    auto.fotos.remove(foto)
    base.commit()


@rutas.get("/fotos/{foto_id}", response_class=Response)
def ver_foto(foto_id: str, base: Base) -> Response:
    jpeg = base.scalar(select(Foto.jpeg).where(Foto.id == foto_id))
    if jpeg is None:
        raise no_esta("esa foto")
    return Response(jpeg, media_type="image/jpeg", headers={"Cache-Control": "public, max-age=31536000, immutable"})
