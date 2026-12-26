"""Topes de uso. Viven en memoria: valen para un solo proceso y se reinician con él."""

from ipaddress import IPv6Address, ip_address
from threading import Lock
from time import monotonic

from fastapi import Request

from .errores import Falla

MINUTO, HORA, DIA = 60, 3600, 86_400
LIMPIAR_DESDE = 10_000


def origen(pedido: Request) -> str:
    """La red de quien pide. En IPv6 una sola casa tiene millones de direcciones: se cuenta el bloque /64."""
    texto = pedido.client.host if pedido.client else ""
    try:
        ip = ip_address(texto)
    except ValueError:
        return texto
    if isinstance(ip, IPv6Address):
        return str(ip.ipv4_mapped) if ip.ipv4_mapped else f"{ip.exploded[:19]}::/64"
    return texto


class Limite:
    """Cuántas veces puede alguien hacer algo en un lapso."""

    def __init__(self, usos: int, segundos: float):
        self.usos, self.segundos = usos, segundos
        self._vistos: dict[str, tuple[float, int]] = {}
        self._limpieza = 0.0
        self._candado = Lock()

    def usar(self, quien: str | int) -> None:
        quien, ahora = str(quien), monotonic()
        with self._candado:
            if len(self._vistos) > LIMPIAR_DESDE and ahora - self._limpieza > MINUTO:
                self._limpieza = ahora
                self._vistos = {q: v for q, v in self._vistos.items() if ahora - v[0] < self.segundos}
            inicio, usos = self._vistos.get(quien, (ahora, 0))
            if ahora - inicio >= self.segundos:
                inicio, usos = ahora, 0
            if usos >= self.usos:
                espera = max(1, round(inicio + self.segundos - ahora))
                raise Falla(429, "tope", "Demasiados intentos. Espera un poco y vuelve a probar.", espera=espera)
            self._vistos[quien] = inicio, usos + 1

    def olvidar(self, quien: str) -> None:
        with self._candado:
            self._vistos.pop(quien, None)

    def __call__(self, pedido: Request) -> None:
        self.usar(origen(pedido))
