"""Reservar, ver y cancelar. El precio siempre lo pone el servidor."""

import re
import secrets
from datetime import date, datetime, timedelta
from typing import Annotated, Literal

from fastapi import APIRouter
from pydantic import AfterValidator, BaseModel, Field, model_validator
from sqlalchemy import insert, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, joinedload, selectinload

from .base import LA_PAZ, Base, ahora, hoy
from .catalogo import ocupadas
from .cuentas import Nombre, Persona
from .errores import Falla, no_esta
from .limite import HORA, Limite
from .modelos import Alquiler, Auto, Aviso, Cuenta, Estadia, Hotel, Pago, Pasaje, Reserva, Ruta
from .vigencia import empieza

FILAS = 15
MAX_PASAJEROS = 6
MAX_NOCHES = 60
MAX_ADELANTO = timedelta(days=330)
LETRAS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

rutas = APIRouter(tags=["Reservas"])
compras = Limite(40, HORA)


def _asiento(v: str) -> str:
    m = re.fullmatch(r"([1-9]\d?)([A-F])", v)
    if not m or int(m[1]) > FILAS:
        raise ValueError("Ese asiento no existe")
    return v


Asiento = Annotated[str, AfterValidator(_asiento)]


class PedidoVuelo(BaseModel):
    ruta: int
    ida: date
    vuelta: date | None = None
    pasajeros: Annotated[list[Nombre], Field(min_length=1, max_length=MAX_PASAJEROS)]
    asientos_ida: list[Asiento]
    asientos_vuelta: list[Asiento] = []

    @model_validator(mode="after")
    def completo(self):
        n = len(self.pasajeros)
        for lista, esperados in ((self.asientos_ida, n), (self.asientos_vuelta, n if self.vuelta else 0)):
            if len(lista) != esperados or len(set(lista)) != len(lista):
                raise ValueError("Elige un asiento distinto para cada pasajero en cada vuelo")
        if self.vuelta and not 0 < (self.vuelta - self.ida).days <= MAX_NOCHES:
            raise ValueError(f"El regreso va después de la ida, hasta {MAX_NOCHES} días")
        return self


def _fechas(desde: date, hasta: date) -> None:
    if not 0 < (hasta - desde).days <= MAX_NOCHES:
        raise ValueError(f"Revisa las fechas: el final va después del inicio, hasta {MAX_NOCHES} días")


class PedidoHotel(BaseModel):
    id: int
    entra: date
    sale: date
    habitaciones: Annotated[int, Field(ge=1, le=MAX_PASAJEROS)] = 1

    @model_validator(mode="after")
    def en_orden(self):
        _fechas(self.entra, self.sale)
        return self


class PedidoAuto(BaseModel):
    id: int
    desde: date
    hasta: date

    @model_validator(mode="after")
    def en_orden(self):
        _fechas(self.desde, self.hasta)
        return self


class Pedido(BaseModel):
    intento: Annotated[str, Field(min_length=8, max_length=36)]
    pago: Literal["Tarjeta", "QR", "Transferencia"]
    # Lo que la persona vio en pantalla. Si ya no coincide, no se cobra.
    total: int
    vuelo: PedidoVuelo | None = None
    hotel: PedidoHotel | None = None
    auto: PedidoAuto | None = None

    @model_validator(mode="after")
    def algo(self):
        if not (self.vuelo or self.hotel or self.auto):
            raise ValueError("Elige un vuelo, un hotel o un auto")
        return self


class PasajeVisto(BaseModel):
    pasajero: str
    asiento: str


class TramoVisto(BaseModel):
    vuelo: str
    aerolinea: str
    destino: str
    regreso: bool
    dia: date
    sale: int
    minutos: int
    precio: int
    pasajes: list[PasajeVisto]


class HotelVisto(BaseModel):
    id: int
    nombre: str
    ciudad: str
    foto: str | None
    entra: date
    sale: date
    habitaciones: int
    noche: int


class AutoVisto(BaseModel):
    id: int
    nombre: str
    ciudad: str
    dueno: str
    foto: str | None
    desde: date
    hasta: date
    dia: int


class ReservaVista(BaseModel):
    codigo: str
    creada: datetime
    cancelada: bool
    se_puede_cancelar: bool
    pago: str
    subtotal: int
    descuento: int
    vuelos: list[TramoVisto]
    hotel: HotelVisto | None
    auto: AutoVisto | None


def _vista(r: Reserva, rutas_: dict[int, Ruta]) -> ReservaVista:
    tramos = []
    for regreso in (False, True):
        pasajes = [p for p in r.pasajes if p.regreso == regreso]
        if pasajes:
            ruta = rutas_[pasajes[0].ruta_id]
            tramos.append(
                TramoVisto(
                    vuelo=ruta.vuelo,
                    aerolinea=ruta.aerolinea,
                    destino=ruta.destino,
                    regreso=regreso,
                    dia=pasajes[0].dia,
                    sale=ruta.vuelve if regreso else ruta.sale,
                    minutos=ruta.minutos,
                    precio=pasajes[0].precio,
                    pasajes=[PasajeVisto(pasajero=p.pasajero, asiento=p.asiento) for p in pasajes],
                )
            )
    e, a = r.estadia, r.alquiler
    return ReservaVista(
        codigo=r.codigo,
        creada=r.creada.astimezone(LA_PAZ),
        cancelada=r.cancelada is not None,
        se_puede_cancelar=r.cancelada is None and empieza(r) > hoy(),
        pago=r.pagos[0].metodo,
        subtotal=r.subtotal,
        descuento=r.descuento,
        vuelos=tramos,
        hotel=e
        and HotelVisto(
            id=e.hotel_id, nombre=e.hotel.nombre, ciudad=e.hotel.ciudad, foto=e.hotel.foto,
            entra=e.entra, sale=e.sale, habitaciones=e.habitaciones, noche=e.noche,
        ),
        auto=a
        and AutoVisto(
            id=a.auto_id, nombre=a.auto.nombre, ciudad=a.auto.ciudad, dueno=a.auto.dueno.nombre,
            foto=a.auto.fotos[0].id if a.auto.fotos else None, desde=a.desde, hasta=a.hasta, dia=a.dia,
        ),
    )  # fmt: skip


COMPLETA = (
    selectinload(Reserva.pasajes),
    selectinload(Reserva.pagos),
    joinedload(Reserva.estadia).joinedload(Estadia.hotel),
    joinedload(Reserva.alquiler).joinedload(Alquiler.auto).joinedload(Auto.dueno),
    joinedload(Reserva.alquiler).joinedload(Alquiler.auto).selectinload(Auto.fotos),
)


def _rutas_de(base: Session, reservas: list[Reserva]) -> dict[int, Ruta]:
    ids = {p.ruta_id for r in reservas for p in r.pasajes}
    return {r.id: r for r in base.scalars(select(Ruta).where(Ruta.id.in_(ids)))} if ids else {}


def _leer(base: Session, *donde) -> ReservaVista | None:
    r = base.scalar(select(Reserva).where(*donde).options(*COMPLETA).execution_options(populate_existing=True))
    return r and _vista(r, _rutas_de(base, [r]))


def _en_fecha(dia: date) -> None:
    if dia < hoy():
        raise Falla(422, "fechas", "Esa fecha ya pasó.")
    if dia > hoy() + MAX_ADELANTO:
        raise Falla(422, "fechas", "Todavía no se puede reservar para esa fecha.")


def _pasajes(base: Session, v: PedidoVuelo) -> list[dict]:
    ruta = base.get(Ruta, v.ruta)
    if ruta is None or not ruta.activa:
        raise Falla(409, "vuelo", "Ese vuelo ya no se vende.")
    _en_fecha(v.ida)
    for dia in filter(None, (v.ida, v.vuelta)):
        if str(dia.isoweekday()) not in ruta.dias:
            raise Falla(422, "vuelo", f"El vuelo {ruta.vuelo} no sale ese día.")
    momento = ahora()
    if v.ida == momento.date() and ruta.sale <= momento.hour * 60 + momento.minute:
        raise Falla(409, "vuelo", "Ese vuelo ya partió.")
    tramos = [(v.ida, False, v.asientos_ida)] + ([(v.vuelta, True, v.asientos_vuelta)] if v.vuelta else [])
    return [
        {"ruta_id": ruta.id, "dia": d, "regreso": reg, "asiento": a, "pasajero": p, "orden": n, "precio": ruta.precio}
        for d, reg, asientos in tramos
        for n, (p, a) in enumerate(zip(v.pasajeros, asientos, strict=True))
    ]


def _estadia(base: Session, h: PedidoHotel) -> Estadia:
    # Bloqueado: dos personas no pueden quedarse con la última habitación.
    hotel = base.get(Hotel, h.id, with_for_update={"key_share": True})
    if hotel is None or not hotel.activo:
        raise Falla(409, "hotel", "Ese hotel ya no recibe reservas.")
    _en_fecha(h.entra)
    libres = hotel.habitaciones - ocupadas(base, h.id, h.entra, h.sale)
    if h.habitaciones > libres:
        quedan = (
            "No quedan habitaciones"
            if libres <= 0
            else f"Solo quedan {libres} habitaciones"
            if libres > 1
            else "Solo queda una habitación"
        )
        raise Falla(409, "hotel_lleno", f"{quedan} en {hotel.nombre} para esas fechas.")
    return Estadia(hotel_id=h.id, entra=h.entra, sale=h.sale, habitaciones=h.habitaciones, noche=hotel.noche, vigente=True)


def _alquiler(base: Session, a: PedidoAuto, cuenta: Cuenta) -> tuple[Alquiler, Auto]:
    auto = base.scalar(select(Auto).where(Auto.id == a.id).with_for_update(key_share=True))
    if auto is None or auto.retirado or not auto.disponible:
        raise Falla(409, "auto", "Ese auto ya no está en alquiler.")
    if auto.dueno_id == cuenta.id:
        raise Falla(409, "auto", "Ese auto es tuyo.")
    _en_fecha(a.desde)
    return Alquiler(auto_id=a.id, desde=a.desde, hasta=a.hasta, dia=auto.dia, vigente=True), auto


def _periodo(desde: date, hasta: date) -> str:
    return f"del {desde.day}/{desde.month} al {hasta.day}/{hasta.month}"


def _ocupados_ahora(base: Session, pasajes: list[dict]) -> str:
    malos = []
    for p in pasajes:
        igual = [getattr(Pasaje, c) == p[c] for c in ("ruta_id", "dia", "regreso", "asiento")]
        if base.scalar(select(Pasaje.id).where(*igual, Pasaje.vigente)):
            malos.append(p["asiento"])
    if len(malos) == 1:
        return f"El asiento {malos[0]} se acaba de ocupar. Elige otro."
    return (
        f"Los asientos {', '.join(malos)} se acaban de ocupar. Elige otros."
        if malos
        else "Un asiento se acaba de ocupar. Elige otro."
    )


@rutas.post("/reservas", status_code=201)
def reservar(d: Pedido, base: Base, cuenta: Persona) -> ReservaVista:
    """Compra todo o nada: si falla una parte, no queda ninguna."""
    compras.usar(cuenta.id)
    # Una compra a la vez por cuenta: así el descuento y los pedidos repetidos salen bien.
    base.refresh(cuenta, with_for_update={"key_share": True})
    if repetida := _leer(base, Reserva.cuenta_id == cuenta.id, Reserva.intento == d.intento):
        return repetida

    pasajes = _pasajes(base, d.vuelo) if d.vuelo else []
    estadia = _estadia(base, d.hotel) if d.hotel else None
    alquiler, auto = _alquiler(base, d.auto, cuenta) if d.auto else (None, None)

    subtotal = sum(p["precio"] for p in pasajes)
    if estadia:
        subtotal += estadia.noche * estadia.habitaciones * (estadia.sale - estadia.entra).days
    if alquiler:
        subtotal += alquiler.dia * (alquiler.hasta - alquiler.desde).days
    descuento = (subtotal + 5) // 10 if es_frecuente(base, cuenta.id) else 0
    if d.total != subtotal - descuento:
        raise Falla(409, "precio", f"El precio cambió: ahora son {subtotal - descuento} USD. Revísalo antes de pagar.")

    reserva = Reserva(
        codigo="".join(secrets.choice(LETRAS) for _ in range(6)), cuenta_id=cuenta.id, intento=d.intento,
        subtotal=subtotal, descuento=descuento, estadia=estadia, alquiler=alquiler,
        pagos=[Pago(metodo=d.pago, monto=d.total)],
    )  # fmt: skip
    if auto:
        texto = f"{cuenta.nombre} alquiló tu {auto.nombre} {_periodo(d.auto.desde, d.auto.hasta)}."
        base.add(Aviso(cuenta_id=auto.dueno_id, texto=texto))
    base.add(reserva)
    try:
        base.flush()
        if pasajes:
            # Siempre en el mismo orden, para que dos compras cruzadas no se bloqueen entre sí.
            orden = sorted(pasajes, key=lambda p: (p["regreso"], p["asiento"]))
            base.execute(insert(Pasaje), [p | {"reserva_id": reserva.id, "vigente": True} for p in orden])
        base.commit()
    except IntegrityError as e:
        regla = e.orig.diag.constraint_name
        base.rollback()
        if regla == "un_asiento":
            raise Falla(409, "asiento_ocupado", _ocupados_ahora(base, pasajes)) from None
        if regla == "un_alquiler":
            raise Falla(409, "auto_ocupado", "Ese auto ya está alquilado en esas fechas.") from None
        raise
    return _leer(base, Reserva.id == reserva.id)


def es_frecuente(base: Session, cuenta_id: int) -> bool:
    """Desde la segunda reserva, como en la primera versión."""
    return base.scalar(select(Reserva.id).where(Reserva.cuenta_id == cuenta_id, Reserva.cancelada.is_(None)).limit(1)) is not None


class MisReservas(BaseModel):
    frecuente: bool
    reservas: list[ReservaVista]


@rutas.get("/reservas")
def mis_reservas(base: Base, cuenta: Persona) -> MisReservas:
    propias = select(Reserva).where(Reserva.cuenta_id == cuenta.id).options(*COMPLETA)
    todas = base.scalars(propias.order_by(Reserva.id.desc())).all()
    rutas_ = _rutas_de(base, todas)
    return MisReservas(frecuente=any(r.cancelada is None for r in todas), reservas=[_vista(r, rutas_) for r in todas])


@rutas.post("/reservas/{codigo}/cancelar")
def cancelar(codigo: str, base: Base, cuenta: Persona) -> ReservaVista:
    """Hasta el día anterior. Devuelve todo el dinero y libera asientos, habitaciones y auto."""
    base.refresh(cuenta, with_for_update={"key_share": True})
    r = base.scalar(select(Reserva).where(Reserva.codigo == codigo, Reserva.cuenta_id == cuenta.id).options(*COMPLETA))
    if r is None:
        raise no_esta("esa reserva")
    if r.cancelada is None:
        if empieza(r) <= hoy():
            raise Falla(409, "tarde", "Solo se puede cancelar hasta el día anterior.")
        r.cancelada = ahora()
        for parte in (*r.pasajes, r.estadia, r.alquiler):
            if parte:
                parte.vigente = False
        r.pagos.append(Pago(metodo=r.pagos[0].metodo, monto=-(r.subtotal - r.descuento)))
        if a := r.alquiler:
            texto = f"{cuenta.nombre} canceló el alquiler de tu {a.auto.nombre} {_periodo(a.desde, a.hasta)}."
            base.add(Aviso(cuenta_id=a.auto.dueno_id, texto=texto))
        base.commit()
    return _leer(base, Reserva.id == r.id)
