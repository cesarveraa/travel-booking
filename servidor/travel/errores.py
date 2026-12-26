"""Un solo formato de error: {codigo, detail, campos?}. `detail` se muestra tal cual en la app."""

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse


class Falla(Exception):
    def __init__(self, estado: int, codigo: str, detail: str, campos: dict | None = None, espera: int = 0):
        super().__init__(detail)
        self.estado, self.espera = estado, espera
        self.cuerpo = {"codigo": codigo, "detail": detail} | ({"campos": campos} if campos else {})


def no_esta(que: str) -> Falla:
    return Falla(404, "no_esta", f"No se encontró {que}.")


MENSAJES = {
    "missing": "Falta este dato",
    "string_too_short": "Escribe al menos {min_length} letras",
    "string_too_long": "Escribe como máximo {max_length} letras",
    "greater_than_equal": "Debe ser {ge} o más",
    "less_than_equal": "Debe ser {le} o menos",
    "too_short": "Falta al menos {min_length}",
    "too_long": "Como máximo {max_length}",
    "int_parsing": "Debe ser un número entero",
    "int_from_float": "Debe ser un número entero",
}


def _mensaje(error: dict) -> str:
    if error["type"] == "value_error":
        return error["msg"].removeprefix("Value error, ")
    texto = MENSAJES.get(error["type"], "Este dato no es válido")
    return texto.format(**error.get("ctx", {}))


def instalar(app: FastAPI) -> None:
    @app.exception_handler(Falla)
    async def falla(_: Request, e: Falla):
        return JSONResponse(e.cuerpo, e.estado, {"Retry-After": str(e.espera)} if e.espera else None)

    @app.exception_handler(RequestValidationError)
    async def invalido(_: Request, e: RequestValidationError):
        campos = {}
        for error in e.errors():
            lugar = ".".join(str(p) for p in error["loc"] if p not in ("body", "query", "path"))
            campos[lugar or "pedido"] = _mensaje(error)
        lugar, mensaje = next(iter(campos.items()))
        return JSONResponse(Falla(422, "datos", f"{mensaje} ({lugar}).", campos).cuerpo, 422)
