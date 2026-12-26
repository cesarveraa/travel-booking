"""Las pruebas hablan por HTTP con el servidor encendido y una base PostgreSQL vacía.

BASE_PRUEBAS es la dirección de un PostgreSQL donde se puedan crear bases. Se crea una y se borra al final.
"""

import itertools
import os
import socket
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta
from uuid import uuid4

import httpx
import pytest
import uvicorn
from sqlalchemy import create_engine, make_url, text

ORIGEN = os.environ.get("BASE_PRUEBAS", "postgresql+psycopg://travel:pruebas@127.0.0.1:55440/postgres")
_n = itertools.count(1)
_vuelos = itertools.count(1)


@pytest.fixture(scope="session")
def url():
    nombre = f"pruebas_{uuid4().hex[:8]}"
    maestra = create_engine(ORIGEN, isolation_level="AUTOCOMMIT")
    with maestra.connect() as con:
        con.execute(text(f"CREATE DATABASE {nombre}"))
    os.environ["BASE_URL"] = make_url(ORIGEN).set(database=nombre).render_as_string(hide_password=False)
    os.environ["EJEMPLOS"] = "1"
    from travel import cuentas
    from travel.app import app

    # Las pruebas crean muchas cuentas desde una sola dirección.
    cuentas.altas.usos = cuentas.ingresos.usos = 10_000
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        puerto = s.getsockname()[1]
    servidor = uvicorn.Server(uvicorn.Config(app, port=puerto, log_level="warning"))
    hilo = threading.Thread(target=servidor.run)
    hilo.start()
    while not servidor.started:
        assert hilo.is_alive(), "El servidor no arrancó"
        time.sleep(0.05)
    yield f"http://127.0.0.1:{puerto}"
    servidor.should_exit = True
    hilo.join()
    with maestra.connect() as con:
        con.execute(text(f"DROP DATABASE {nombre} WITH (FORCE)"))


@pytest.fixture
def sql(url):
    """Lee o cambia la base sin pasar por el servidor."""
    motor = create_engine(os.environ["BASE_URL"])

    def hacer(consulta, **datos):
        with motor.begin() as con:
            r = con.execute(text(consulta), datos)
            return r.all() if r.returns_rows else r.rowcount

    yield hacer
    motor.dispose()


class Persona:
    def __init__(self, url, sesion=None, cuenta=None):
        self.cuenta = cuenta
        self.http = httpx.Client(base_url=url, timeout=20, headers={"Authorization": f"Bearer {sesion}"} if sesion else {})

    def ok(self, metodo, ruta, json=None, **resto):
        r = self.http.request(metodo, ruta, json=json, **resto)
        assert r.status_code < 300, f"{metodo} {ruta}: {r.status_code} {r.text}"
        return r.json() if r.content else None

    def falla(self, estado, codigo, metodo, ruta, json=None, **resto):
        r = self.http.request(metodo, ruta, json=json, **resto)
        assert (r.status_code, r.json()["codigo"]) == (estado, codigo), r.text
        return r.json()["detail"]

    def reservar(self, total, **partes):
        return self.ok("POST", "/reservas", pedido(total, **partes))

    def entrar(self, correo, clave):
        s = self.ok("POST", "/sesiones", {"correo": correo, "clave": clave})
        return Persona(str(self.http.base_url), s["sesion"], s["cuenta"])


def pedido(total, **partes):
    return {"intento": uuid4().hex, "pago": "Tarjeta", "total": total} | partes


@pytest.fixture
def nadie(url):
    return Persona(url)


@pytest.fixture
def persona(url):
    def crear(nombre="Persona de Prueba"):
        datos = {"nombre": nombre, "correo": f"p{next(_n)}@example.com", "clave": "clave-larga"}
        s = Persona(url).ok("POST", "/cuentas", datos)
        return Persona(url, s["sesion"], s["cuenta"])

    return crear


@pytest.fixture
def admin(nadie):
    return nadie.entrar("admin@example.com", "viaje-de-prueba")


@pytest.fixture
def ruta(admin):
    """Un vuelo nuevo que sale todos los días: así ninguna prueba depende de otra."""
    n = next(_vuelos)
    return admin.ok(
        "POST",
        "/rutas",
        {"vuelo": f"IL {n:03d}", "destino": "LIM", "sale": 540, "vuelve": 780, "minutos": 120, "precio": 100, "dias": "1234567"},
    )


@pytest.fixture
def hotel(admin):
    datos = {"ciudad": "LIM", "nombre": "Hotel de Prueba", "detalle": "", "puntaje": 4, "noche": 50, "habitaciones": 2}
    return admin.ok("POST", "/hoteles", datos)


@pytest.fixture
def auto(persona):
    """Un auto recién publicado y su dueño."""
    dueno = persona("Dueña de Prueba")
    datos = {"ciudad": "LIM", "marca": "Suzuki", "modelo": "Swift", "detalle": "", "plazas": 5, "dia": 30}
    return dueno.ok("POST", "/autos", datos) | {"persona": dueno}


def en(dias):
    """Una fecha a tantos días de hoy, escrita como la pide la API."""
    return (date.today() + timedelta(days=dias)).isoformat()


def vuelo(ruta, *asientos, ida=10, vuelta=None):
    datos = {"ruta": ruta["id"], "ida": en(ida), "pasajeros": [f"Pasajero {a}" for a in asientos], "asientos_ida": list(asientos)}
    return datos | ({"vuelta": en(vuelta), "asientos_vuelta": list(asientos)} if vuelta else {})


def a_la_vez(*acciones):
    """Lanza todas juntas y devuelve los estados HTTP en orden."""
    salida = threading.Barrier(len(acciones))

    def correr(accion):
        salida.wait()
        return accion()

    with ThreadPoolExecutor(len(acciones)) as hilos:
        return sorted(r.status_code for r in hilos.map(correr, acciones))
