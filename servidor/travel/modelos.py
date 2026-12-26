"""Las tablas. Lo que no se puede vender dos veces lo asegura la propia base."""

from datetime import date, datetime

from sqlalchemy import (
    DDL,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    LargeBinary,
    MetaData,
    String,
    UniqueConstraint,
    event,
    false,
    func,
    literal_column,
    true,
)
from sqlalchemy.dialects.postgresql import ExcludeConstraint
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, relationship


class Tabla(DeclarativeBase):
    metadata = MetaData()
    type_annotation_map = {datetime: DateTime(timezone=True)}


# Deja mezclar un número y un rango de fechas en la misma regla de exclusión.
event.listen(Tabla.metadata, "before_create", DDL("CREATE EXTENSION IF NOT EXISTS btree_gist"))


class Cuenta(Tabla):
    """Al borrarla queda la fila sin datos personales, porque otras reservas pueden apuntar a sus autos."""

    __tablename__ = "cuentas"
    id: Mapped[int] = mapped_column(primary_key=True)
    nombre: Mapped[str] = mapped_column(String(60))
    correo: Mapped[str | None] = mapped_column(String(120), unique=True)
    clave: Mapped[str | None] = mapped_column(String(200))
    admin: Mapped[bool] = mapped_column(server_default=false())
    creada: Mapped[datetime] = mapped_column(server_default=func.now())


class Sesion(Tabla):
    __tablename__ = "sesiones"
    huella: Mapped[str] = mapped_column(String(64), primary_key=True)
    cuenta_id: Mapped[int] = mapped_column(ForeignKey("cuentas.id"), index=True)
    vence: Mapped[datetime]


class Ciudad(Tabla):
    __tablename__ = "ciudades"
    codigo: Mapped[str] = mapped_column(String(3), primary_key=True)
    nombre: Mapped[str] = mapped_column(String(40))
    utc: Mapped[int]


class Aerolinea(Tabla):
    __tablename__ = "aerolineas"
    codigo: Mapped[str] = mapped_column(String(2), primary_key=True)
    nombre: Mapped[str] = mapped_column(String(40))


class Ruta(Tabla):
    """Un vuelo desde La Paz que se repite ciertos días. Las horas son minutos desde la medianoche."""

    __tablename__ = "rutas"
    id: Mapped[int] = mapped_column(primary_key=True)
    vuelo: Mapped[str] = mapped_column(String(6), unique=True)
    aerolinea: Mapped[str] = mapped_column(ForeignKey("aerolineas.codigo"))
    destino: Mapped[str] = mapped_column(ForeignKey("ciudades.codigo"))
    sale: Mapped[int]
    vuelve: Mapped[int]
    minutos: Mapped[int]
    precio: Mapped[int]
    dias: Mapped[str] = mapped_column(String(7))
    activa: Mapped[bool] = mapped_column(server_default=true())


class Hotel(Tabla):
    __tablename__ = "hoteles"
    id: Mapped[int] = mapped_column(primary_key=True)
    ciudad: Mapped[str] = mapped_column(ForeignKey("ciudades.codigo"), index=True)
    nombre: Mapped[str] = mapped_column(String(60))
    detalle: Mapped[str] = mapped_column(String(300))
    puntaje: Mapped[float]
    noche: Mapped[int]
    habitaciones: Mapped[int]
    foto: Mapped[str | None] = mapped_column(String(40))
    activo: Mapped[bool] = mapped_column(server_default=true())


class Auto(Tabla):
    """Un auto que alguien publica para alquilar."""

    __tablename__ = "autos"
    id: Mapped[int] = mapped_column(primary_key=True)
    dueno_id: Mapped[int] = mapped_column(ForeignKey("cuentas.id"), index=True)
    ciudad: Mapped[str] = mapped_column(ForeignKey("ciudades.codigo"), index=True)
    marca: Mapped[str] = mapped_column(String(30))
    modelo: Mapped[str] = mapped_column(String(40))
    detalle: Mapped[str] = mapped_column(String(500))
    plazas: Mapped[int]
    dia: Mapped[int]
    disponible: Mapped[bool] = mapped_column(server_default=true())
    retirado: Mapped[bool] = mapped_column(server_default=false())
    dueno: Mapped[Cuenta] = relationship()
    fotos: Mapped[list["Foto"]] = relationship(order_by="Foto.orden", cascade="all, delete-orphan")

    @property
    def nombre(self) -> str:
        return f"{self.marca} {self.modelo}"


class Foto(Tabla):
    __tablename__ = "fotos"
    id: Mapped[str] = mapped_column(String(32), primary_key=True)
    auto_id: Mapped[int] = mapped_column(ForeignKey("autos.id"), index=True)
    orden: Mapped[int]
    # Pesan: solo se leen al pedir la foto.
    jpeg: Mapped[bytes] = mapped_column(LargeBinary, deferred=True)


class Reserva(Tabla):
    """Una compra: vuelo, hotel y auto, juntos o por separado. Los montos son dólares enteros."""

    __tablename__ = "reservas"
    __table_args__ = (UniqueConstraint("cuenta_id", "intento", name="un_intento"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    codigo: Mapped[str] = mapped_column(String(6), unique=True)
    cuenta_id: Mapped[int] = mapped_column(ForeignKey("cuentas.id"))
    # Lo inventa la app: si la respuesta se pierde y repite el pedido, no se cobra dos veces.
    intento: Mapped[str] = mapped_column(String(36))
    subtotal: Mapped[int]
    descuento: Mapped[int]
    creada: Mapped[datetime] = mapped_column(server_default=func.now())
    cancelada: Mapped[datetime | None]
    pasajes: Mapped[list["Pasaje"]] = relationship(order_by="Pasaje.orden", cascade="all, delete-orphan")
    estadia: Mapped["Estadia | None"] = relationship(cascade="all, delete-orphan")
    alquiler: Mapped["Alquiler | None"] = relationship(cascade="all, delete-orphan", back_populates="reserva")
    pagos: Mapped[list["Pago"]] = relationship(order_by="Pago.id", cascade="all, delete-orphan")


class Pago(Tabla):
    """Un movimiento simulado: el cobro, y la devolución si se cancela."""

    __tablename__ = "pagos"
    id: Mapped[int] = mapped_column(primary_key=True)
    reserva_id: Mapped[int] = mapped_column(ForeignKey("reservas.id"), index=True)
    metodo: Mapped[str] = mapped_column(String(20))
    monto: Mapped[int]
    hecho: Mapped[datetime] = mapped_column(server_default=func.now())


class Pasaje(Tabla):
    """El asiento de una persona en un vuelo de un día."""

    __tablename__ = "pasajes"
    id: Mapped[int] = mapped_column(primary_key=True)
    reserva_id: Mapped[int] = mapped_column(ForeignKey("reservas.id"), index=True)
    ruta_id: Mapped[int] = mapped_column(ForeignKey("rutas.id"))
    dia: Mapped[date]
    regreso: Mapped[bool]
    asiento: Mapped[str] = mapped_column(String(3))
    pasajero: Mapped[str] = mapped_column(String(60))
    # El lugar en la lista que escribió quien compró.
    orden: Mapped[int]
    precio: Mapped[int]
    vigente: Mapped[bool] = mapped_column(server_default=true())
    __table_args__ = (Index("un_asiento", "ruta_id", "dia", "regreso", "asiento", unique=True, postgresql_where=vigente),)


class Estadia(Tabla):
    __tablename__ = "estadias"
    __table_args__ = (CheckConstraint("sale > entra"),)
    reserva_id: Mapped[int] = mapped_column(ForeignKey("reservas.id"), primary_key=True)
    hotel_id: Mapped[int] = mapped_column(ForeignKey("hoteles.id"), index=True)
    entra: Mapped[date]
    sale: Mapped[date]
    habitaciones: Mapped[int]
    noche: Mapped[int]
    vigente: Mapped[bool] = mapped_column(server_default=true())
    hotel: Mapped[Hotel] = relationship()


class Alquiler(Tabla):
    """El día en que se devuelve el auto ya lo puede tomar otra persona."""

    __tablename__ = "alquileres"
    reserva_id: Mapped[int] = mapped_column(ForeignKey("reservas.id"), primary_key=True)
    auto_id: Mapped[int] = mapped_column(ForeignKey("autos.id"), index=True)
    desde: Mapped[date]
    hasta: Mapped[date]
    dia: Mapped[int]
    vigente: Mapped[bool] = mapped_column(server_default=true())
    auto: Mapped[Auto] = relationship()
    reserva: Mapped[Reserva] = relationship(back_populates="alquiler")
    __table_args__ = (
        CheckConstraint("hasta > desde"),
        ExcludeConstraint(
            ("auto_id", "="),
            (literal_column("daterange(desde, hasta)"), "&&"),
            name="un_alquiler",
            using="gist",
            where=literal_column("vigente"),
        ),
    )


class Guardado(Tabla):
    """Lo que alguien marcó para ver después: `hotel:4`, `auto:12` o `ciudad:LIM`."""

    __tablename__ = "guardados"
    cuenta_id: Mapped[int] = mapped_column(ForeignKey("cuentas.id"), primary_key=True)
    clave: Mapped[str] = mapped_column(String(20), primary_key=True)
    cuando: Mapped[datetime] = mapped_column(server_default=func.now())


class Aviso(Tabla):
    __tablename__ = "avisos"
    id: Mapped[int] = mapped_column(primary_key=True)
    cuenta_id: Mapped[int] = mapped_column(ForeignKey("cuentas.id"), index=True)
    texto: Mapped[str] = mapped_column(String(300))
    creado: Mapped[datetime] = mapped_column(server_default=func.now())
    leido: Mapped[bool] = mapped_column(server_default=false())
