"""Carga el catálogo la primera vez y, si se pide, gente y autos inventados para probar."""

import json
import os
from datetime import timedelta
from pathlib import Path
from uuid import uuid4

from sqlalchemy import insert, select, text
from sqlalchemy.orm import Session

from .base import hoy, motor
from .cuentas import cifrar
from .modelos import Aerolinea, Auto, Ciudad, Cuenta, Foto, Hotel, Pago, Pasaje, Reserva, Ruta

RAIZ = Path(os.environ.get("RAIZ", Path(__file__).parents[2]))
CLAVE = "viaje-de-prueba"
CARGA = 20_240_712  # número cualquiera, para que dos arranques a la vez no carguen dos veces


def _minutos(hora: str) -> int:
    h, m = hora.split(":")
    return int(h) * 60 + int(m)


def cargar(ejemplos: bool) -> None:
    datos = json.loads((RAIZ / "datos/viajes.json").read_text("utf-8"))
    with Session(motor()) as base:
        base.execute(text("SELECT pg_advisory_xact_lock(:n)"), {"n": CARGA})
        if base.scalar(select(Ciudad.codigo).limit(1)) is None:
            _catalogo(base, datos)
            if ejemplos:
                _gente(base, datos["autos"])
        base.commit()


def _catalogo(base: Session, datos: dict) -> None:
    base.add_all(Aerolinea(codigo=c, nombre=n) for c, n in datos["aerolineas"].items())
    base.add_all(Ciudad(**c) for c in datos["ciudades"])
    base.flush()
    for r in datos["rutas"]:
        horas = {c: _minutos(r[c]) for c in ("sale", "vuelve")}
        base.add(Ruta(**{k: v for k, v in r.items() if k != "id"} | horas, aerolinea=r["vuelo"][:2], activa=True))
        base.flush()
    for h in datos["hoteles"]:
        base.add(Hotel(**{k: v for k, v in h.items() if k != "id"}, activo=True))
        base.flush()


def _gente(base: Session, autos: list[dict]) -> None:
    clave = cifrar(CLAVE)
    for nombre, correo, admin in (
        ("Ana Rojas", "ana", False),
        ("Bruno Salas", "bruno", False),
        ("Administración", "admin", True),
    ):
        base.add(Cuenta(nombre=nombre, correo=f"{correo}@example.com", clave=clave, admin=admin))
    # Sin correo ni clave: nadie puede entrar con estas cuentas.
    duenos = {n: Cuenta(nombre=n, admin=False) for n in dict.fromkeys(a["dueno"] for a in autos)}
    base.add_all(duenos.values())
    base.flush()
    for a in autos:
        jpeg = (RAIZ / f"fotos/{a['foto']}.jpg").read_bytes()
        campos = {k: v for k, v in a.items() if k not in ("id", "dueno", "foto")}
        fotos = [Foto(id=uuid4().hex, orden=1, jpeg=jpeg)]
        base.add(Auto(**campos, dueno_id=duenos[a["dueno"]].id, fotos=fotos, disponible=True, retirado=False))
        base.flush()
    _pasajeros(base, list(duenos.values()))


def _pasajeros(base: Session, gente: list[Cuenta]) -> None:
    """Un viajero en cada vuelo de las próximas dos semanas, para que haya asientos tomados."""
    n = 0
    for ruta in base.scalars(select(Ruta).order_by(Ruta.id)).all():
        for d in range(1, 15):
            dia = hoy() + timedelta(days=d)
            if str(dia.isoweekday()) not in ruta.dias:
                continue
            quien = gente[n % len(gente)]
            asientos = [f"{1 + (n * 7 + i * 4) % 15}{'ABCDEF'[(n + i * 5) % 6]}" for i in range(3)]
            nombres = [quien.nombre, "Acompañante Uno", "Acompañante Dos"]
            total = ruta.precio * 3
            r = Reserva(
                codigo=f"EJ{n:04d}", cuenta_id=quien.id, intento=uuid4().hex, subtotal=total, descuento=0,
                pagos=[Pago(metodo="Tarjeta", monto=total)],
            )  # fmt: skip
            base.add(r)
            base.flush()
            fila = {"reserva_id": r.id, "ruta_id": ruta.id, "dia": dia, "regreso": False, "precio": ruta.precio, "vigente": True}
            base.execute(
                insert(Pasaje),
                [
                    fila | {"asiento": a, "pasajero": p, "orden": i}
                    for i, (a, p) in enumerate(zip(asientos, nombres, strict=True))
                ],
            )
            n += 1
