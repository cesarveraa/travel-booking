from datetime import date

from .modelos import Reserva


def empieza(r: Reserva) -> date:
    """El primer día de cualquiera de las partes de la reserva."""
    dias = [p.dia for p in r.pasajes]
    if r.estadia:
        dias.append(r.estadia.entra)
    if r.alquiler:
        dias.append(r.alquiler.desde)
    return min(dias)
