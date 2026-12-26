"""Ciudades, vuelos y hoteles. Los cambia un administrador; los demás solo leen."""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends
from pydantic import AfterValidator, BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from .base import Base
from .cuentas import cuenta_admin
from .errores import Falla, no_esta
from .modelos import Aerolinea, Ciudad, Estadia, Hotel, Pasaje, Ruta

ORIGEN = "LPB"
rutas = APIRouter(tags=["Catálogo"])
admin = APIRouter(tags=["Administración"], dependencies=[Depends(cuenta_admin)])


class Vista(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class CiudadVista(Vista):
    codigo: str
    nombre: str
    utc: int


def _dias(v: str) -> str:
    if not v or set(v) - set("1234567") or len(set(v)) != len(v):
        raise ValueError("Elige los días de la semana, del 1 al 7")
    return "".join(sorted(v))


Texto = Annotated[str, StringConstraints(strip_whitespace=True, min_length=3, max_length=60)]
Minuto = Annotated[int, Field(ge=0, le=1439)]
Codigo = Annotated[str, StringConstraints(pattern=r"^[A-Z]{3}$")]


class RutaDatos(Vista):
    vuelo: Annotated[str, StringConstraints(pattern=r"^[A-Z]{2} \d{3}$")]
    destino: Codigo
    sale: Minuto
    vuelve: Minuto
    minutos: Annotated[int, Field(ge=20, le=1200)]
    precio: Annotated[int, Field(ge=1, le=5000)]
    dias: Annotated[str, AfterValidator(_dias)]


class RutaVista(RutaDatos):
    id: int


class HotelDatos(Vista):
    ciudad: Codigo
    nombre: Texto
    detalle: Annotated[str, StringConstraints(strip_whitespace=True, max_length=300)]
    puntaje: Annotated[float, Field(ge=1, le=5)]
    noche: Annotated[int, Field(ge=1, le=5000)]
    habitaciones: Annotated[int, Field(ge=1, le=1000)]


class HotelVista(HotelDatos):
    id: int
    foto: str | None


class CatalogoVista(BaseModel):
    origen: str
    aerolineas: dict[str, str]
    ciudades: list[CiudadVista]
    rutas: list[RutaVista]
    hoteles: list[HotelVista]


@rutas.get("/catalogo")
def catalogo(base: Base) -> CatalogoVista:
    return CatalogoVista(
        origen=ORIGEN,
        aerolineas={a.codigo: a.nombre for a in base.scalars(select(Aerolinea))},
        ciudades=base.scalars(select(Ciudad).order_by(Ciudad.nombre)).all(),
        rutas=base.scalars(select(Ruta).where(Ruta.activa).order_by(Ruta.sale, Ruta.id)).all(),
        hoteles=base.scalars(select(Hotel).where(Hotel.activo).order_by(Hotel.puntaje.desc(), Hotel.id)).all(),
    )


@rutas.get("/vuelos/{ruta_id}/ocupados")
def ocupados(ruta_id: int, dia: date, regreso: bool, base: Base) -> list[str]:
    """Los asientos que ya tienen dueño en un vuelo."""
    vuelo = (Pasaje.ruta_id == ruta_id, Pasaje.dia == dia, Pasaje.regreso == regreso, Pasaje.vigente)
    return list(base.scalars(select(Pasaje.asiento).where(*vuelo).order_by(Pasaje.asiento)))


def ocupadas(base: Session, hotel_id: int, entra: date, sale: date) -> int:
    """Habitaciones tomadas en la noche más llena entre dos fechas."""
    choca = (Estadia.hotel_id == hotel_id, Estadia.vigente, Estadia.entra < sale, Estadia.sale > entra)
    noches = [0] * (sale - entra).days
    for e in base.scalars(select(Estadia).where(*choca)):
        for n in range(max(0, (e.entra - entra).days), min(len(noches), (e.sale - entra).days)):
            noches[n] += e.habitaciones
    return max(noches)


@rutas.get("/hoteles/{hotel_id}/libres")
def libres(hotel_id: int, entra: date, sale: date, base: Base) -> int:
    """Habitaciones libres durante toda la estadía."""
    if not 0 < (sale - entra).days <= 60:
        raise Falla(422, "fechas", "Revisa las fechas: la salida va después de la entrada, hasta 60 noches.")
    hotel = base.get(Hotel, hotel_id)
    if hotel is None or not hotel.activo:
        raise no_esta("ese hotel")
    return max(0, hotel.habitaciones - ocupadas(base, hotel_id, entra, sale))


def _guardar(base: Session, fila: Ruta | Hotel) -> None:
    base.add(fila)
    try:
        base.commit()
    except IntegrityError as e:
        if "unique" in str(e.orig):
            raise Falla(409, "vuelo_usado", "Ya hay un vuelo con ese número.") from None
        raise Falla(422, "ciudad", "Esa ciudad o esa aerolínea no están en el catálogo.") from None


def _destino_valido(d: RutaDatos) -> None:
    if d.destino == ORIGEN:
        raise Falla(422, "destino", "El destino no puede ser la ciudad de salida.")


@admin.post("/rutas", status_code=201)
def crear_ruta(d: RutaDatos, base: Base) -> RutaVista:
    _destino_valido(d)
    ruta = Ruta(**d.model_dump(), aerolinea=d.vuelo[:2], activa=True)
    _guardar(base, ruta)
    return ruta


@admin.put("/rutas/{ruta_id}")
def cambiar_ruta(ruta_id: int, d: RutaDatos, base: Base) -> RutaVista:
    ruta = base.get(Ruta, ruta_id, with_for_update={"key_share": True})
    if ruta is None or not ruta.activa:
        raise no_esta("ese vuelo")
    if d.destino != ruta.destino:
        raise Falla(409, "destino", "El destino no se cambia: retira este vuelo y crea otro.")
    for campo, valor in d.model_dump().items():
        setattr(ruta, campo, valor)
    ruta.aerolinea = d.vuelo[:2]
    _guardar(base, ruta)
    return ruta


@admin.delete("/rutas/{ruta_id}", status_code=204)
def retirar_ruta(ruta_id: int, base: Base) -> None:
    """Deja de venderse. Quienes ya compraron conservan su pasaje."""
    ruta = base.get(Ruta, ruta_id)
    if ruta is None or not ruta.activa:
        raise no_esta("ese vuelo")
    ruta.activa = False
    base.commit()


@admin.post("/hoteles", status_code=201)
def crear_hotel(d: HotelDatos, base: Base) -> HotelVista:
    hotel = Hotel(**d.model_dump(), activo=True)
    _guardar(base, hotel)
    return hotel


@admin.put("/hoteles/{hotel_id}")
def cambiar_hotel(hotel_id: int, d: HotelDatos, base: Base) -> HotelVista:
    hotel = base.get(Hotel, hotel_id, with_for_update={"key_share": True})
    if hotel is None or not hotel.activo:
        raise no_esta("ese hotel")
    if d.ciudad != hotel.ciudad:
        raise Falla(409, "ciudad", "La ciudad no se cambia: retira este hotel y crea otro.")
    for campo, valor in d.model_dump().items():
        setattr(hotel, campo, valor)
    _guardar(base, hotel)
    return hotel


@admin.delete("/hoteles/{hotel_id}", status_code=204)
def retirar_hotel(hotel_id: int, base: Base) -> None:
    hotel = base.get(Hotel, hotel_id)
    if hotel is None or not hotel.activo:
        raise no_esta("ese hotel")
    hotel.activo = False
    base.commit()
