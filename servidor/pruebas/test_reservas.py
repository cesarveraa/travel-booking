from datetime import date, timedelta

import pytest
from conftest import a_la_vez, en, pedido, vuelo


def ocupados(p, ruta, dia=10, regreso=False):
    return p.ok("GET", f"/vuelos/{ruta['id']}/ocupados", params={"dia": en(dia), "regreso": regreso})


def test_viaje_completo(persona, ruta, hotel, auto, sql):
    p = persona()
    total = 100 * 2 * 2 + 50 * 4 + 30 * 4
    r = p.reservar(
        total,
        vuelo=vuelo(ruta, "3A", "3B", ida=10, vuelta=14),
        hotel={"id": hotel["id"], "entra": en(10), "sale": en(14)},
        auto={"id": auto["id"], "desde": en(10), "hasta": en(14)},
    )
    assert (r["subtotal"], r["descuento"], r["cancelada"], r["se_puede_cancelar"]) == (total, 0, False, True)
    ida, regreso = r["vuelos"]
    assert (ida["dia"], ida["sale"], ida["regreso"]) == (en(10), 540, False)
    assert (regreso["dia"], regreso["sale"], regreso["regreso"]) == (en(14), 780, True)
    assert ida["pasajes"] == [{"pasajero": "Pasajero 3A", "asiento": "3A"}, {"pasajero": "Pasajero 3B", "asiento": "3B"}]
    assert (r["hotel"]["nombre"], r["auto"]["nombre"], r["auto"]["dueno"]) == (
        "Hotel de Prueba",
        "Suzuki Swift",
        "Dueña de Prueba",
    )
    assert p.ok("GET", "/reservas") == {"frecuente": True, "reservas": [r]}
    assert ocupados(p, ruta) == ocupados(p, ruta, 14, True) == ["3A", "3B"]
    assert ocupados(p, ruta, 14) == ocupados(p, ruta, 11) == []
    pagos = sql("SELECT metodo, monto FROM pagos JOIN reservas r ON r.id = reserva_id WHERE codigo = :c", c=r["codigo"])
    assert [tuple(x) for x in pagos] == [("Tarjeta", total)]


def test_los_pasajeros_salen_en_el_orden_en_que_se_escribieron(persona, ruta):
    v = vuelo(ruta, "9F", "2A") | {"pasajeros": ["Zoe", "Abel"]}
    r = persona().reservar(200, vuelo=v)
    assert [x["pasajero"] for x in r["vuelos"][0]["pasajes"]] == ["Zoe", "Abel"]


def test_dos_personas_por_el_mismo_asiento(persona, ruta):
    gente = [persona() for _ in range(8)]
    estados = a_la_vez(
        *[
            lambda p=p, i=i: p.http.post("/reservas", json=pedido(200, vuelo=vuelo(ruta, "7C", f"{i + 1}A")))
            for i, p in enumerate(gente)
        ]
    )
    assert estados == [201] + [409] * 7
    # Quien perdió 7C tampoco se quedó con su otro asiento.
    assert len(ocupados(gente[0], ruta)) == 2


def test_asientos_cruzados_no_se_traban(persona, ruta):
    a, b = persona(), persona()
    for d in range(10, 16):
        estados = a_la_vez(
            lambda d=d: a.http.post("/reservas", json=pedido(a_pagar(a, 200), vuelo=vuelo(ruta, "1A", "2B", ida=d))),
            lambda d=d: b.http.post("/reservas", json=pedido(a_pagar(b, 200), vuelo=vuelo(ruta, "2B", "1A", ida=d))),
        )
        assert estados == [201, 409]


def a_pagar(p, subtotal):
    return subtotal - (subtotal + 5) // 10 if p.ok("GET", "/reservas")["frecuente"] else subtotal


def test_asiento_ocupado_dice_cual(persona, ruta):
    persona().reservar(100, vuelo=vuelo(ruta, "5D"))
    detalle = persona().falla(409, "asiento_ocupado", "POST", "/reservas", pedido(200, vuelo=vuelo(ruta, "5C", "5D")))
    assert detalle == "El asiento 5D se acaba de ocupar. Elige otro."


def test_repetir_el_pedido_no_cobra_dos_veces(persona, ruta, sql):
    p, d = persona(), pedido(100, vuelo=vuelo(ruta, "1A"))
    assert a_la_vez(*[lambda: p.http.post("/reservas", json=d)] * 4) == [201] * 4
    assert len(p.ok("GET", "/reservas")["reservas"]) == 1
    assert (
        sql("SELECT count(*) FROM pagos JOIN reservas r ON r.id = reserva_id WHERE cuenta_id = :c", c=p.cuenta["id"])[0][0] == 1
    )
    # El mismo identificador en otra cuenta es otra compra.
    persona().falla(409, "asiento_ocupado", "POST", "/reservas", d)


def test_descuento_desde_la_segunda(persona, ruta):
    p = persona()
    p.reservar(100, vuelo=vuelo(ruta, "1A"))
    p.falla(409, "precio", "POST", "/reservas", pedido(300, vuelo=vuelo(ruta, "2A", "2B", "2C")))
    r = p.reservar(270, vuelo=vuelo(ruta, "2A", "2B", "2C"))
    assert r["descuento"] == 30
    for x in p.ok("GET", "/reservas")["reservas"]:
        p.ok("POST", f"/reservas/{x['codigo']}/cancelar")
    assert p.ok("GET", "/reservas")["frecuente"] is False
    p.reservar(100, vuelo=vuelo(ruta, "1A"))


def test_dos_compras_juntas_de_la_misma_cuenta(persona, ruta):
    """Solo una puede ser la primera: la otra ya tiene descuento y su total no coincide."""
    p = persona()
    compras = [lambda a=a: p.http.post("/reservas", json=pedido(100, vuelo=vuelo(ruta, a))) for a in ("1A", "1B")]
    assert a_la_vez(*compras) == [201, 409]


def test_cancelar_devuelve_y_libera(persona, ruta, hotel, auto, sql):
    p = persona("Luis Paz")
    partes = {
        "vuelo": vuelo(ruta, "4A"),
        "hotel": {"id": hotel["id"], "entra": en(10), "sale": en(12), "habitaciones": 2},
        "auto": {"id": auto["id"], "desde": en(10), "hasta": en(12)},
    }
    r = p.reservar(100 + 200 + 60, **partes)
    libres = {"entra": en(10), "sale": en(12)}
    assert p.ok("GET", f"/hoteles/{hotel['id']}/libres", params=libres) == 0
    persona().falla(404, "no_esta", "POST", f"/reservas/{r['codigo']}/cancelar")

    r = p.ok("POST", f"/reservas/{r['codigo']}/cancelar")
    assert (r["cancelada"], r["se_puede_cancelar"]) == (True, False)
    assert p.ok("POST", f"/reservas/{r['codigo']}/cancelar") == r
    pagos = sql("SELECT monto FROM pagos JOIN reservas r ON r.id = reserva_id WHERE codigo = :c ORDER BY pagos.id", c=r["codigo"])
    assert [x.monto for x in pagos] == [360, -360]
    assert ocupados(p, ruta) == []
    assert p.ok("GET", f"/hoteles/{hotel['id']}/libres", params=libres) == 2
    persona().reservar(360, **partes)
    textos = [a["texto"] for a in auto["persona"].ok("GET", "/avisos")]
    assert [t.split(" del ")[0] for t in textos] == [
        "Persona de Prueba alquiló tu Suzuki Swift",
        "Luis Paz canceló el alquiler de tu Suzuki Swift",
        "Luis Paz alquiló tu Suzuki Swift",
    ]


def test_el_dia_del_viaje_ya_no_se_cancela(persona, ruta, sql):
    p = persona()
    r = p.reservar(100, vuelo=vuelo(ruta, "1A"))
    sql("UPDATE pasajes SET dia = CURRENT_DATE - 1 FROM reservas r WHERE r.id = reserva_id AND codigo = :c", c=r["codigo"])
    assert p.ok("GET", "/reservas")["reservas"][0]["se_puede_cancelar"] is False
    p.falla(409, "tarde", "POST", f"/reservas/{r['codigo']}/cancelar")


def test_ultima_habitacion(persona, hotel):
    gente = [persona() for _ in range(6)]
    h = {"id": hotel["id"], "entra": en(5), "sale": en(7)}
    assert a_la_vez(*[lambda p=p: p.http.post("/reservas", json=pedido(100, hotel=h)) for p in gente]) == [201] * 2 + [409] * 4


def test_el_hotel_se_cuenta_noche_por_noche(persona, hotel):
    """Dos estadías seguidas no se suman: cada noche hay una sola habitación tomada."""
    p = [persona() for _ in range(5)]
    p[0].reservar(100, hotel={"id": hotel["id"], "entra": en(5), "sale": en(7)})
    p[1].reservar(100, hotel={"id": hotel["id"], "entra": en(7), "sale": en(9)})
    p[2].reservar(200, hotel={"id": hotel["id"], "entra": en(5), "sale": en(9)})
    todo = {"id": hotel["id"], "entra": en(4), "sale": en(6)}
    assert p[3].falla(409, "hotel_lleno", "POST", "/reservas", pedido(100, hotel=todo)).startswith("No quedan habitaciones")
    p[4].reservar(100, hotel={"id": hotel["id"], "entra": en(9), "sale": en(11)})


def test_un_auto_no_se_alquila_dos_veces(persona, auto):
    gente = [persona() for _ in range(6)]
    a = {"id": auto["id"], "desde": en(5), "hasta": en(8)}
    assert a_la_vez(*[lambda p=p: p.http.post("/reservas", json=pedido(90, auto=a)) for p in gente]) == [201] + [409] * 5
    persona().falla(409, "auto_ocupado", "POST", "/reservas", pedido(30, auto=a | {"desde": en(7)}))
    # El día que lo devuelven ya se puede tomar.
    persona().reservar(60, auto={"id": auto["id"], "desde": en(8), "hasta": en(10)})
    persona().reservar(60, auto={"id": auto["id"], "desde": en(3), "hasta": en(5)})


def test_dos_duenos_se_alquilan_a_la_vez(persona):
    datos = {"ciudad": "LIM", "marca": "Kia", "modelo": "Rio", "detalle": "", "plazas": 5, "dia": 20}
    a, b = persona(), persona()
    de_a, de_b = a.ok("POST", "/autos", datos), b.ok("POST", "/autos", datos)
    for d in range(1, 9):
        total = 20 if d == 1 else 18
        fechas = {"desde": en(d), "hasta": en(d + 1)}
        estados = a_la_vez(
            lambda f=fechas, t=total: a.http.post("/reservas", json=pedido(t, auto={"id": de_b["id"]} | f)),
            lambda f=fechas, t=total: b.http.post("/reservas", json=pedido(t, auto={"id": de_a["id"]} | f)),
        )
        assert estados == [201, 201]


def test_todo_o_nada(persona, ruta, hotel):
    persona().reservar(100, hotel={"id": hotel["id"], "entra": en(10), "sale": en(11), "habitaciones": 2})
    lleno = {"id": hotel["id"], "entra": en(10), "sale": en(12)}
    p = persona()
    p.falla(409, "hotel_lleno", "POST", "/reservas", pedido(200, vuelo=vuelo(ruta, "8A"), hotel=lleno))
    assert ocupados(p, ruta) == []
    assert p.ok("GET", "/reservas") == {"frecuente": False, "reservas": []}


@pytest.mark.parametrize(
    "cambio",
    [
        {"asientos_ida": ["1A"]},
        {"asientos_ida": ["1A", "1A"]},
        {"asientos_ida": ["1A", "16A"]},
        {"asientos_ida": ["1A", "1G"]},
        {"asientos_ida": ["1A", "01B"]},
        {"pasajeros": ["Ana Rojas", " "]},
        {"vuelta": en(9), "asientos_vuelta": ["1A", "1B"]},
        {"vuelta": en(12)},
        {"asientos_vuelta": ["1A", "1B"]},
        {"ida": en(-1)},
        {"ida": en(400)},
    ],
)
def test_vuelos_mal_armados(persona, ruta, cambio):
    r = persona().http.post("/reservas", json=pedido(200, vuelo=vuelo(ruta, "1A", "1B") | cambio))
    assert r.status_code == 422, r.text


def test_el_vuelo_no_sale_ese_dia(admin, persona, ruta):
    dia = date.today() + timedelta(days=10)
    datos = {k: v for k, v in ruta.items() if k != "id"} | {"dias": str(dia.isoweekday())}
    admin.ok("PUT", f"/rutas/{ruta['id']}", datos)
    p = persona()
    p.falla(422, "vuelo", "POST", "/reservas", pedido(100, vuelo=vuelo(ruta, "1A", ida=11)))
    p.reservar(100, vuelo=vuelo(ruta, "1A", ida=10))


def test_sin_nada_o_sin_cuenta(nadie, persona, ruta):
    persona().falla(422, "datos", "POST", "/reservas", pedido(0))
    nadie.falla(401, "sesion", "POST", "/reservas", pedido(100, vuelo=vuelo(ruta, "1A")))
