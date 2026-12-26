from conftest import en, vuelo


def test_registro_entrada_y_salida(nadie, persona, sql):
    p = persona("Ana María")
    correo = p.cuenta["correo"]
    assert p.ok("GET", "/cuenta") == p.cuenta == {"id": p.cuenta["id"], "nombre": "Ana María", "correo": correo, "admin": False}
    otra = nadie.entrar(correo.upper(), "clave-larga")
    otra.ok("DELETE", "/sesiones")
    otra.falla(401, "sesion", "GET", "/cuenta")
    p.ok("GET", "/cuenta")
    guardada = sql("SELECT clave FROM cuentas WHERE correo = :c", c=correo)[0].clave
    assert "clave-larga" not in guardada


def test_rechazos_al_entrar(nadie, persona):
    correo = persona().cuenta["correo"]
    alta = {"nombre": "Otra", "correo": correo, "clave": "clave-larga"}
    nadie.falla(409, "correo_usado", "POST", "/cuentas", alta)
    nadie.falla(422, "datos", "POST", "/cuentas", alta | {"correo": "nuevo@example.com", "clave": "corta"})
    nadie.falla(422, "datos", "POST", "/cuentas", alta | {"correo": "sin-arroba"})
    mala = nadie.falla(401, "clave", "POST", "/sesiones", {"correo": correo, "clave": "equivocada"})
    assert mala == nadie.falla(401, "clave", "POST", "/sesiones", {"correo": "nadie@example.com", "clave": "equivocada"})
    nadie.falla(401, "sesion", "GET", "/reservas")


def test_adivinar_la_clave_tiene_tope(nadie, persona):
    correo = persona().cuenta["correo"]
    for _ in range(10):
        nadie.falla(401, "clave", "POST", "/sesiones", {"correo": correo, "clave": "equivocada"})
    nadie.falla(429, "tope", "POST", "/sesiones", {"correo": correo, "clave": "clave-larga"})


def test_sesion_vencida(persona, sql):
    p = persona()
    sql("UPDATE sesiones SET vence = now() - interval '1 minute' WHERE cuenta_id = :c", c=p.cuenta["id"])
    p.falla(401, "sesion", "GET", "/cuenta")


def test_las_cuentas_de_ejemplo_sin_correo_no_se_pueden_usar(nadie):
    nadie.falla(422, "datos", "POST", "/sesiones", {"correo": "", "clave": ""})


def test_borrar_la_cuenta(persona, ruta, auto, sql):
    dueno, p = auto["persona"], persona()
    r = p.reservar(100, vuelo=vuelo(ruta, "1A"))
    p.falla(403, "clave", "POST", "/cuenta/borrar", {"clave": "otra"})
    p.falla(409, "pendiente", "POST", "/cuenta/borrar", {"clave": "clave-larga"})
    p.ok("POST", f"/reservas/{r['codigo']}/cancelar")

    r = p.reservar(60, auto={"id": auto["id"], "desde": en(3), "hasta": en(5)})
    dueno.falla(409, "pendiente", "POST", "/cuenta/borrar", {"clave": "clave-larga"})
    p.ok("POST", f"/reservas/{r['codigo']}/cancelar")

    dueno.ok("POST", "/cuenta/borrar", {"clave": "clave-larga"})
    dueno.falla(401, "sesion", "GET", "/cuenta")
    fila = sql("SELECT nombre, correo, clave FROM cuentas WHERE id = :c", c=dueno.cuenta["id"])[0]
    assert tuple(fila) == ("Cuenta borrada", None, None)
    # La reserva cancelada de la otra persona se sigue viendo.
    assert p.ok("GET", "/reservas")["reservas"][0]["auto"]["dueno"] == "Cuenta borrada"

    p.ok("POST", "/cuenta/borrar", {"clave": "clave-larga"})
    assert sql("SELECT count(*) FROM reservas WHERE cuenta_id = :c", c=p.cuenta["id"])[0][0] == 0
