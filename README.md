# Travel Booking

App para reservar vuelos, hoteles y autos, y para alquilar el auto propio a otras personas. Incluye la app para Android, el servidor y la base de datos.

<p>
  <img src="docs/inicio.png" width="24%" alt="Portada, con el buscador de viajes y los destinos">
  <img src="docs/salidas.png" width="24%" alt="Tablero de salidas de La Paz">
  <img src="docs/asientos.png" width="24%" alt="Mapa de asientos de un vuelo">
  <img src="docs/pases.png" width="24%" alt="Pases de abordar de una reserva">
</p>

## Qué hace

- Busca viajes por destino, fechas y pasajeros, y muestra las salidas de cada día en un tablero de aeropuerto.
- Arma el viaje: regreso, hasta seis pasajeros, asientos, hotel y auto, con la cuenta siempre a la vista.
- Reserva también un hotel o un auto por separado.
- Permite publicar un auto con fotos y precio, ver quién lo alquiló y recibir un aviso.
- Entrega un pase de abordar por pasajero, con un código de barras que se puede leer.
- Guarda destinos, hoteles y autos para después.
- Permite cancelar hasta el día anterior y descuenta el 10 % desde la segunda reserva.
- Da a los administradores una pantalla para cambiar los vuelos y los hoteles.

<p>
  <img src="docs/autos.png" width="24%" alt="Autos que ofrecen otras personas">
  <img src="docs/alquilar.png" width="24%" alt="Alquiler de un auto, con las fechas y la cuenta">
  <img src="docs/mis-autos.png" width="24%" alt="Un auto propio y quién lo alquiló">
  <img src="docs/reservas.png" width="24%" alt="Lista de reservas">
</p>

Las aerolíneas, los vuelos y los hoteles son inventados, y el pago es simulado.

## Cómo correrla

Hacen falta [Docker](https://docs.docker.com/get-started/get-docker/) y [Flutter](https://docs.flutter.dev/get-started/install).

```bash
git clone https://github.com/cesarveraa/travel-booking.git
cd travel-booking
docker compose up --build -d
flutter run --dart-define=SERVIDOR=http://10.0.2.2:8000
```

`10.0.2.2` es esta computadora vista desde el emulador de Android. En un teléfono de la misma red, enciende el servidor con `ESCUCHA=0.0.0.0 docker compose up --build -d` y usa la IP de la computadora.

Se crean tres cuentas de ejemplo: `ana@example.com`, `bruno@example.com` y `admin@example.com`, con la contraseña `viaje-de-prueba`. Para abrir el servidor a otras personas hay que usar `EJEMPLOS=0`, una `CLAVE_BASE` propia y HTTPS. Una cuenta se vuelve administradora con `docker compose exec servidor python -m travel.hacer_admin correo`.

Sin `SERVIDOR`, la app corre como demostración: no pide cuenta y guarda todo en el dispositivo.

## Versión web

La demostración se puede probar en [cesarveraa.github.io/travel-booking](https://cesarveraa.github.io/travel-booking/). Ahí los asientos ocupados son simulados y los autos publicados solo se ven en ese navegador.

## Cómo está hecha

| Parte | Qué hay |
| --- | --- |
| [`lib/`](lib) | La app, en Flutter. Usa el servidor ([`servidor.dart`](lib/servidor.dart)) o el propio dispositivo ([`telefono.dart`](lib/telefono.dart)) |
| [`servidor/`](servidor) | La API, en Python con FastAPI |
| [`modelos.py`](servidor/travel/modelos.py) | Las tablas de PostgreSQL y sus reglas |
| [`viajes.json`](datos/viajes.json) | Ciudades, rutas, hoteles y autos de ejemplo |

Una reserva se guarda entera o no se guarda. La base de datos impide que dos personas tengan el mismo asiento o el mismo auto en las mismas fechas, aunque paguen a la vez. Si se corta la conexión y se repite el pago, no se reserva dos veces.

El servidor calcula siempre el precio. Si cambió mientras se armaba el viaje, la app lo avisa antes de cobrar. A las fotos se les quitan los datos de ubicación al subirlas.

## Pruebas

```bash
flutter test
```

Las del servidor necesitan un PostgreSQL donde crear una base temporal:

```bash
docker run --rm -d -p 127.0.0.1:55440:5432 -e POSTGRES_USER=travel -e POSTGRES_PASSWORD=pruebas postgres:18-alpine
cd servidor
pip install -r requirements-pruebas.txt
pytest
```

En GitHub se corre además la app contra el servidor encendido con Docker.

## Límites

- No reserva viajes de verdad, no cobra ni consulta vuelos reales.
- No confirma el correo ni permite recuperar la contraseña.
- Los avisos se ven al abrir la app; no llegan como notificación.
- Todos los vuelos salen de La Paz.
- Se probó en un emulador de Android. Falta probarla en un teléfono.

## Equipo

La versión de 2024 la hicimos Cesar Vera, Christian Mendoza e Ignacio Garcia, con Firebase. La versión de 2026 es de Cesar Vera: conserva el diseño y agrega el servidor propio, el tablero, los asientos, los pases y las pruebas.

Las fotos son de Wikimedia Commons y son ilustrativas; los autores y licencias están en [`fotos/CREDITOS.md`](fotos/CREDITOS.md). Letra: [B612](https://fonts.google.com/specimen/B612), diseñada para cabinas de avión, con licencia OFL.

## Contacto

Cesar Vera: [LinkedIn](https://www.linkedin.com/in/cesar-mateo-vera) o [cesar.vera.andrade@gmail.com](mailto:cesar.vera.andrade@gmail.com).
