import json
from pathlib import Path

from conftest import en, pedido, vuelo

RUTA = {"vuelo": "CD 900", "destino": "BOG", "sale": 600, "vuelve": 900, "minutos": 225, "precio": 210, "dias": "531"}


def test_catalogo_de_ejemplo(nadie):
    datos = json.loads((Path(__file__).parents[2] / "datos/viajes.json").read_text("utf-8"))
    c = nadie.ok("GET", "/catalogo")
    assert (c["origen"], len(c["ciudades"])) == ("LPB", len(datos["ciudades"]))
    # La app usa el mismo archivo sin servidor: los identificadores tienen que coincidir.
    rutas = {r["id"]: r for r in c["rutas"]}
    for r in datos["rutas"]:
        assert {k: rutas[r["id"]][k] for k in ("vuelo", "destino", "precio", "dias")} == {
            k: r[k] for k in ("vuelo", "destino", "precio", "dias")
        }
    hoteles = {h["id"]: h for h in c["hoteles"]}
    assert all(hoteles[h["id"]] == h for h in datos["hoteles"])
    autos = {a["id"]: a for a in nadie.ok("GET", "/autos")}
    assert all(autos[a["id"]]["dueno"] == a["dueno"] and len(autos[a["id"]]["fotos"]) == 1 for a in datos["autos"])


def test_solo_un_administrador_cambia_el_catalogo(nadie, persona, ruta, hotel):
    for quien, estado, codigo in ((nadie, 401, "sesion"), (persona(), 403, "permiso")):
        quien.falla(estado, codigo, "POST", "/rutas", RUTA)
        quien.falla(estado, codigo, "PUT", f"/rutas/{ruta['id']}", RUTA)
        quien.falla(estado, codigo, "DELETE", f"/rutas/{ruta['id']}")
        quien.falla(estado, codigo, "DELETE", f"/hoteles/{hotel['id']}")


def test_vuelos(admin, persona):
    r = admin.ok("POST", "/rutas", RUTA)
    assert r["dias"] == "135"
    admin.falla(409, "vuelo_usado", "POST", "/rutas", RUTA)
    admin.falla(422, "ciudad", "POST", "/rutas", RUTA | {"vuelo": "ZZ 100"})
    admin.falla(422, "ciudad", "POST", "/rutas", RUTA | {"vuelo": "CD 901", "destino": "XXX"})
    admin.falla(422, "destino", "POST", "/rutas", RUTA | {"vuelo": "CD 901", "destino": "LPB"})
    admin.falla(422, "datos", "POST", "/rutas", RUTA | {"vuelo": "CD 901", "dias": "18"})

    admin.ok("PUT", f"/rutas/{r['id']}", RUTA | {"dias": "1234567"})
    p = persona()
    p.reservar(210, vuelo=vuelo(r, "1A"))
    admin.ok("PUT", f"/rutas/{r['id']}", RUTA | {"dias": "1234567", "precio": 500})
    admin.falla(409, "destino", "PUT", f"/rutas/{r['id']}", RUTA | {"destino": "LIM"})
    admin.ok("DELETE", f"/rutas/{r['id']}")
    assert r["id"] not in [x["id"] for x in admin.ok("GET", "/catalogo")["rutas"]]
    p.falla(409, "vuelo", "POST", "/reservas", pedido(450, vuelo=vuelo(r, "1B")))
    tramo = p.ok("GET", "/reservas")["reservas"][0]["vuelos"][0]
    assert (tramo["vuelo"], tramo["precio"]) == ("CD 900", 210)


def test_hoteles(admin, nadie, persona, hotel):
    ruta = f"/hoteles/{hotel['id']}"
    datos = {k: v for k, v in hotel.items() if k not in ("id", "foto")}
    assert admin.ok("PUT", ruta, datos | {"noche": 70})["noche"] == 70
    admin.falla(409, "ciudad", "PUT", ruta, datos | {"ciudad": "CUZ"})
    nadie.falla(422, "fechas", "GET", f"{ruta}/libres", params={"entra": en(3), "sale": en(3)})
    admin.ok("DELETE", ruta)
    nadie.falla(404, "no_esta", "GET", f"{ruta}/libres", params={"entra": en(3), "sale": en(4)})
    persona().falla(409, "hotel", "POST", "/reservas", pedido(70, hotel={"id": hotel["id"], "entra": en(3), "sale": en(4)}))


def test_guardados_y_avisos(persona, hotel, auto):
    p = persona()
    claves = [f"hotel:{hotel['id']}", f"auto:{auto['id']}", "ciudad:LIM"]
    for c in (*claves, claves[0]):
        p.ok("PUT", f"/guardados/{c}")
    assert sorted(p.ok("GET", "/guardados")) == sorted(claves)
    p.ok("DELETE", f"/guardados/{claves[0]}")
    assert sorted(p.ok("GET", "/guardados")) == sorted(claves[1:])
    assert persona().ok("GET", "/guardados") == []
    p.falla(422, "clave", "PUT", "/guardados/vuelo:1")
    p.falla(404, "no_esta", "PUT", "/guardados/ciudad:XXX")
    p.falla(404, "no_esta", "PUT", "/guardados/hotel:999999999")

    p.reservar(30, auto={"id": auto["id"], "desde": en(2), "hasta": en(3)})
    dueno = auto["persona"]
    assert [a["leido"] for a in dueno.ok("GET", "/avisos")] == [False]
    dueno.ok("POST", "/avisos/leidos")
    assert [a["leido"] for a in dueno.ok("GET", "/avisos")] == [True]
    assert p.ok("GET", "/avisos") == []


def test_salud(nadie):
    assert nadie.ok("GET", "/salud") == {"bien": True}
