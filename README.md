# Travel Booking

App para reservar vuelo, hotel y auto en un solo viaje. Se puede probar en [cesarveraa.github.io/travel-booking](https://cesarveraa.github.io/travel-booking/).

![Tablero de salidas de La Paz](docs/tablero.png)

## Qué hace

- Muestra las salidas de cada día en un tablero de aeropuerto.
- Arma el viaje: regreso, hasta seis pasajeros, asientos, hotel y auto, con la cuenta siempre a la vista.
- Entrega un pase de abordar por pasajero, con un código de barras que se puede leer.
- Guarda los viajes y permite cancelarlos antes del día de salida.
- Descuenta el 10 % a los viajeros frecuentes, desde la segunda reserva.

![Pases de abordar de ida y vuelta](docs/pases.png)

Las aerolíneas, los vuelos y los hoteles son inventados, y el pago es simulado. Todo se guarda en el dispositivo, sin cuentas ni servidor.

## Cómo correrla

Con [Flutter](https://docs.flutter.dev/get-started/install):

```bash
git clone https://github.com/cesarveraa/travel-booking.git
cd travel-booking
flutter run
```

Las pruebas se corren con `flutter test`.

## Cómo está hecha

| Archivo | Qué hay |
| --- | --- |
| [`viajes.json`](datos/viajes.json) | Ciudades, rutas, hoteles y autos |
| [`catalogo.dart`](lib/catalogo.dart) | Los vuelos de cada día, con la hora de cada ciudad |
| [`reserva.dart`](lib/reserva.dart) | La cuenta, los asientos, el descuento y las cancelaciones |
| [`paletas.dart`](lib/paletas.dart) | Las letras que giran en el tablero |
| [`codigo39.dart`](lib/codigo39.dart) | El código de barras del pase, en formato Code 39 |

La primera versión fue un proyecto de 2024 con Firebase. En 2026 se agregaron el tablero, el mapa de asientos, los pases, las cancelaciones y las pruebas.

## Límites

- No reserva viajes de verdad ni consulta vuelos reales.
- Los asientos ocupados por otras personas son simulados.
- Se probó en el navegador. Todavía falta probar esta versión en un teléfono Android.

## Equipo

La versión de 2024 la hicimos Cesar Vera, Christian Mendoza e Ignacio Garcia. La versión de 2026 es de Cesar Vera.

Letra: [B612](https://fonts.google.com/specimen/B612), diseñada para cabinas de avión, con licencia OFL.

## Contacto

Cesar Vera: [LinkedIn](https://www.linkedin.com/in/cesar-mateo-vera) o [cesar.vera.andrade@gmail.com](mailto:cesar.vera.andrade@gmail.com).
