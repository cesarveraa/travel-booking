import io

from conftest import en, pedido
from PIL import Image

DATOS = {"ciudad": "UYU", "marca": "Suzuki", "modelo": "Jimny", "detalle": "4x4", "plazas": 4, "dia": 45}


def foto(formato="JPEG", lado=2000, **extra):
    salida = io.BytesIO()
    Image.new("RGB", (lado, lado // 2), "navy").save(salida, formato, **extra)
    return salida.getvalue()


def test_publicar_con_fotos(nadie, persona):
    p = persona("Rosa Lima")
    a = p.ok("POST", "/autos", DATOS)
    assert (a["dueno"], a["mio"], a["fotos"]) == ("Rosa Lima", True, [])

    exif = Image.Exif()
    exif[0x8825] = {1: "S", 2: (16.0, 30.0, 0.0)}
    exif[0x010F] = "MarcaDelTelefono"
    original = foto(exif=exif)
    assert b"MarcaDelTelefono" in original
    n = p.ok("POST", f"/autos/{a['id']}/fotos", content=original)
    r = nadie.http.get(f"/fotos/{n}")
    imagen = Image.open(io.BytesIO(r.content))
    assert (r.headers["content-type"], imagen.size, dict(imagen.getexif())) == ("image/jpeg", (1280, 640), {})

    p.ok("POST", f"/autos/{a['id']}/fotos", content=foto("PNG", 100))
    visto = nadie.ok("GET", f"/autos/{a['id']}")
    assert (visto["fotos"][0], len(visto["fotos"]), visto["mio"], visto["ocupado"]) == (n, 2, False, [])
    p.ok("DELETE", f"/autos/{a['id']}/fotos/{n}")
    nadie.falla(404, "no_esta", "GET", f"/fotos/{n}")


def test_fotos_rechazadas(persona):
    p = persona()
    a = p.ok("POST", "/autos", DATOS)
    ruta = f"/autos/{a['id']}/fotos"
    p.falla(422, "foto", "POST", ruta, content=b"<svg onload=alert(1)>")
    p.falla(422, "foto", "POST", ruta, content=foto()[:300])
    p.falla(422, "foto", "POST", ruta, content=b"")
    p.falla(413, "foto_grande", "POST", ruta, content=b"x" * (6 * 1024 * 1024 + 1))
    p.falla(413, "foto_grande", "POST", ruta, content=foto("PNG", 9200))
    persona().falla(404, "no_esta", "POST", ruta, content=foto())
    for _ in range(5):
        p.ok("POST", ruta, content=foto(lado=50))
    p.falla(409, "muchas", "POST", ruta, content=foto(lado=50))


def test_buscar_por_ciudad_y_fechas(nadie, persona, auto):
    def ids(**filtro):
        return [a["id"] for a in nadie.ok("GET", "/autos", params=filtro)]

    persona().reservar(90, auto={"id": auto["id"], "desde": en(5), "hasta": en(8)})
    assert auto["id"] in ids() and auto["id"] in ids(ciudad="LIM") and auto["id"] not in ids(ciudad="CUZ")
    for desde, hasta, libre in ((1, 5, True), (8, 9, True), (1, 6, False), (7, 9, False), (6, 7, False), (4, 9, False)):
        assert (auto["id"] in ids(ciudad="LIM", desde=en(desde), hasta=en(hasta))) is libre, (desde, hasta)
    assert nadie.ok("GET", f"/autos/{auto['id']}")["ocupado"] == [{"desde": en(5), "hasta": en(8)}]


def test_cambiar_y_retirar(nadie, persona, auto):
    dueno, p, ruta = auto["persona"], persona("Inés Vaca"), f"/autos/{auto['id']}"
    cambio = {k: auto[k] for k in ("ciudad", "marca", "modelo", "detalle", "plazas")} | {"dia": 40}
    p.falla(404, "no_esta", "PUT", ruta, cambio)
    p.falla(404, "no_esta", "DELETE", ruta)
    r = p.reservar(60, auto={"id": auto["id"], "desde": en(5), "hasta": en(7)})
    dueno.ok("PUT", ruta, cambio)
    assert p.ok("GET", "/reservas")["reservas"][0]["auto"]["dia"] == 30
    dueno.falla(409, "pendiente", "PUT", ruta, cambio | {"ciudad": "CUZ"})
    dueno.falla(409, "pendiente", "DELETE", ruta)
    mio = dueno.ok("GET", "/autos/mios")[0]
    assert mio["alquileres"] == [
        {"codigo": r["codigo"], "quien": "Inés Vaca", "desde": en(5), "hasta": en(7), "total": 60, "cancelado": False}
    ]

    dueno.ok("PUT", ruta, cambio | {"disponible": False})
    otra = persona()
    otra.falla(409, "auto", "POST", "/reservas", pedido(40, auto={"id": auto["id"], "desde": en(8), "hasta": en(9)}))
    assert auto["id"] not in [a["id"] for a in nadie.ok("GET", "/autos")]

    p.ok("POST", f"/reservas/{r['codigo']}/cancelar")
    dueno.ok("DELETE", ruta)
    nadie.falla(404, "no_esta", "GET", ruta)
    assert dueno.ok("GET", "/autos/mios") == []
    assert p.ok("GET", "/reservas")["reservas"][0]["auto"]["nombre"] == "Suzuki Swift"


def test_rechazos(nadie, persona, auto):
    nadie.falla(401, "sesion", "POST", "/autos", DATOS)
    p = persona()
    p.falla(422, "ciudad", "POST", "/autos", DATOS | {"ciudad": "XXX"})
    p.falla(422, "datos", "POST", "/autos", DATOS | {"dia": 0})
    propio = {"id": auto["id"], "desde": en(1), "hasta": en(2)}
    auto["persona"].falla(409, "auto", "POST", "/reservas", pedido(30, auto=propio))
