"""Cuentas y sesiones. La clave se guarda con scrypt y de la sesión solo se guarda su huella."""

import hashlib
import hmac
import secrets
from datetime import timedelta
from typing import Annotated

from fastapi import APIRouter, Depends, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, ConfigDict, StringConstraints
from sqlalchemy import delete, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from .base import Base, ahora, hoy
from .errores import Falla
from .limite import DIA, MINUTO, Limite, origen
from .modelos import Alquiler, Auto, Aviso, Cuenta, Foto, Guardado, Reserva, Sesion
from .vigencia import empieza

DIAS_SESION = 90

rutas = APIRouter(tags=["Cuentas"])
altas = Limite(10, DIA)
ingresos = Limite(100, 15 * MINUTO)
fallos = Limite(10, 15 * MINUTO)
credencial = HTTPBearer(auto_error=False)

Correo = Annotated[
    str,
    StringConstraints(strip_whitespace=True, to_lower=True, max_length=120, pattern=r"^\s*[^@\s]+@[^@\s]+\.[^@\s]+\s*$"),
]
Clave = Annotated[str, StringConstraints(min_length=8, max_length=128)]
ClaveEscrita = Annotated[str, StringConstraints(max_length=128)]
Nombre = Annotated[str, StringConstraints(strip_whitespace=True, min_length=2, max_length=60)]


class Alta(BaseModel):
    nombre: Nombre
    correo: Correo
    clave: Clave


class Ingreso(BaseModel):
    correo: Correo
    clave: ClaveEscrita


class Baja(BaseModel):
    clave: ClaveEscrita


class CuentaVista(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    nombre: str
    correo: str
    admin: bool


class SesionVista(BaseModel):
    sesion: str
    cuenta: CuentaVista


def cifrar(clave: str, sal: bytes | None = None) -> str:
    sal = sal or secrets.token_bytes(16)
    return f"{sal.hex()}${hashlib.scrypt(clave.encode(), salt=sal, n=2**14, r=8, p=1).hex()}"


def coincide(clave: str, guardada: str) -> bool:
    return hmac.compare_digest(cifrar(clave, bytes.fromhex(guardada.split("$")[0])), guardada)


# Para que un correo sin cuenta tarde lo mismo que una clave equivocada.
NADIE = cifrar(secrets.token_hex())


def huella(sesion: str) -> str:
    return hashlib.sha256(sesion.encode()).hexdigest()


def cuenta_opcional(base: Base, enviada: Annotated[HTTPAuthorizationCredentials | None, Depends(credencial)]) -> Cuenta | None:
    if enviada is None:
        return None
    cuenta = base.scalar(
        select(Cuenta)
        .join(Sesion, Sesion.cuenta_id == Cuenta.id)
        .where(Sesion.huella == huella(enviada.credentials), Sesion.vence > ahora())
    )
    if cuenta is None:
        raise Falla(401, "sesion", "Tu sesión venció. Vuelve a entrar.")
    return cuenta


def cuenta_obligatoria(cuenta: Annotated[Cuenta | None, Depends(cuenta_opcional)]) -> Cuenta:
    if cuenta is None:
        raise Falla(401, "sesion", "Entra a tu cuenta para hacer esto.")
    return cuenta


Quiza = Annotated[Cuenta | None, Depends(cuenta_opcional)]
Persona = Annotated[Cuenta, Depends(cuenta_obligatoria)]


def cuenta_admin(cuenta: Persona) -> Cuenta:
    if not cuenta.admin:
        raise Falla(403, "permiso", "Solo un administrador puede hacer esto.")
    return cuenta


def _abrir(base: Session, cuenta: Cuenta) -> SesionVista:
    codigo = secrets.token_urlsafe(32)
    base.execute(delete(Sesion).where(Sesion.vence <= ahora()))
    base.add(Sesion(huella=huella(codigo), cuenta_id=cuenta.id, vence=ahora() + timedelta(days=DIAS_SESION)))
    base.commit()
    return SesionVista(sesion=codigo, cuenta=CuentaVista.model_validate(cuenta))


@rutas.post("/cuentas", status_code=201, dependencies=[Depends(altas)])
def registrarse(alta: Alta, base: Base) -> SesionVista:
    cuenta = Cuenta(nombre=alta.nombre, correo=alta.correo, clave=cifrar(alta.clave), admin=False)
    base.add(cuenta)
    try:
        base.flush()
    except IntegrityError:
        raise Falla(409, "correo_usado", "Ya hay una cuenta con ese correo.") from None
    return _abrir(base, cuenta)


@rutas.post("/sesiones", status_code=201, dependencies=[Depends(ingresos)])
def entrar(ingreso: Ingreso, base: Base, pedido: Request) -> SesionVista:
    quien = f"{origen(pedido)} {ingreso.correo}"
    fallos.usar(quien)
    cuenta = base.scalar(select(Cuenta).where(Cuenta.correo == ingreso.correo))
    if not coincide(ingreso.clave, cuenta.clave if cuenta else NADIE):
        raise Falla(401, "clave", "El correo o la contraseña no coinciden.")
    fallos.olvidar(quien)
    return _abrir(base, cuenta)


@rutas.delete("/sesiones", status_code=204)
def salir(_: Persona, base: Base, enviada: Annotated[HTTPAuthorizationCredentials, Depends(credencial)]) -> None:
    base.execute(delete(Sesion).where(Sesion.huella == huella(enviada.credentials)))
    base.commit()


@rutas.get("/cuenta")
def mi_cuenta(cuenta: Persona) -> CuentaVista:
    return CuentaVista.model_validate(cuenta)


@rutas.post("/cuenta/borrar", status_code=204)
def borrar_cuenta(baja: Baja, cuenta: Persona, base: Base) -> None:
    quien = f"baja {cuenta.id}"
    fallos.usar(quien)
    if not coincide(baja.clave, cuenta.clave):
        raise Falla(403, "clave", "La contraseña no coincide.")
    fallos.olvidar(quien)
    # Con la cuenta bloqueada no puede entrar una reserva nueva a mitad de camino.
    base.refresh(cuenta, with_for_update={"key_share": True})
    mias = select(Auto.id).where(Auto.dueno_id == cuenta.id)
    base.scalars(select(Auto).where(Auto.dueno_id == cuenta.id).with_for_update(key_share=True)).all()
    if base.scalar(select(Alquiler).where(Alquiler.auto_id.in_(mias), Alquiler.vigente, Alquiler.hasta > hoy()).limit(1)):
        raise Falla(409, "pendiente", "Alguien tiene alquilado uno de tus autos. Espera a que lo devuelva.")
    reservas = base.scalars(select(Reserva).where(Reserva.cuenta_id == cuenta.id)).all()
    if any(r.cancelada is None and empieza(r) > hoy() for r in reservas):
        raise Falla(409, "pendiente", "Tienes viajes por delante. Cancélalos antes de borrar la cuenta.")
    for r in reservas:
        base.delete(r)
    base.execute(delete(Foto).where(Foto.auto_id.in_(mias)))
    base.execute(update(Auto).where(Auto.dueno_id == cuenta.id).values(retirado=True))
    for tabla in (Sesion, Guardado, Aviso):
        base.execute(delete(tabla).where(tabla.cuenta_id == cuenta.id))
    cuenta.nombre, cuenta.correo, cuenta.clave, cuenta.admin = "Cuenta borrada", None, None, False
    base.commit()
