# Deportes Móvil

Juego de deportes para Android en el que **tu celular es la raqueta o el bat**: el giroscopio y el acelerómetro detectan el swing. Se juega en línea, cada quien desde su casa.

Hecho con **Godot 4.8** (GDScript). Gratis y sin anuncios.

## Modos de juego

### Pantalla + celular (como el Wii) ← modo principal
- **La pantalla** (PC, proyector o tele) abre la página web del juego, muestra un **código de sala** y ahí se ve el partido.
- **El celular es la raqueta:** en la app toca **Jugar con pantalla**, escribe el código y haz swing. No hace falta mirarlo.
- El celular **vibra** para avisarte cuándo pegar (*tic… TOC*) y cuando le das.
- **1 celular** = tú contra la CPU. **2 celulares** = Jugador 1 contra Jugador 2.
- Antes de cada partido hay un **calentamiento** de 4 golpes que mide el retraso de tu celular y de la pantalla, y lo compensa.
- Dificultad **Fácil, Normal o Difícil.** En Fácil la pelota va más lenta y la ventana para pegar es de ±300 ms.

### Tenis en el celular (solo)
El mismo juego, todo en el celular, contra la CPU. También tiene los tres niveles de dificultad.

### Cómo se juega
- Tu personaje **corre solo** hacia la pelota. Tú solo decides **cuándo** y **qué tan fuerte** pegas.
- **Temprano = cruzado, tarde = paralelo.** Pegar a tiempo la manda al centro.
- **Más fuerte = más rápida y profunda,** pero con más riesgo de que salga.
- Gana quien llega primero a 3 juegos (con iguales y ventaja).

## Puesta en marcha (una sola vez)

1. **Servidor de salas (gratis, en Render):** entra a [render.com](https://render.com) con tu cuenta de GitHub → **New → Blueprint** → elige este repositorio → **Apply**. Usa el archivo `render.yaml`.
2. **Página de la pantalla (gratis, en GitHub Pages):** en este repositorio, **Settings → Pages → Source: GitHub Actions**. La página queda en `https://renesalascold-rgb.github.io/DeportesMovil/`.

El plan gratuito de Render apaga el servidor tras 15 minutos sin uso; la primera conexión del día tarda alrededor de un minuto.

### Laboratorio de swing (fase 0)

- **Gráfica en vivo** del giro (amarillo) y la aceleración (azul). Las barras verdes marcan cada swing detectado.
- **Calibrar:** 3 s quieto, 3 swings suaves y 3 fuertes. Ajusta los umbrales a tu celular y aprende cómo lo agarras.
- **Práctica de ritmo:** suena *tic, tic, tic, TOC* y debes pegar justo en el TOC. Cuenta como golpe si le das a ±150 ms. La meta es atinarle a 9 de cada 10.
- **Usar desfase medido como compensación:** si siempre pegas "tarde" por la latencia del audio, mide y corrige ese desfase.

## Cómo instalarlo en tu celular

1. Abre en el celular la página del repositorio en GitHub → **Releases** → **Última versión**.
2. Descarga `DeportesMovil.apk`.
3. Ábrelo. Si Android lo pide, permite "instalar apps de fuentes desconocidas" para tu navegador.
4. Cada vez que se sube código nuevo, GitHub compila otra vez solo (tarda unos 5 min). Descarga la nueva versión e instálala encima.

## Cómo probar la fase 0

1. Toca **Calibrar** y sigue las instrucciones (celular como mango, pantalla hacia ti).
2. Haz swings libres: debe aparecer DERECHA o REVÉS y la potencia.
3. Toca **Práctica de ritmo** y haz unas 10 rondas.
4. Si el "desfase típico" sale siempre parecido (por ejemplo +90 ms), toca **Usar desfase medido como compensación**.
5. Cuéntame cuántos aciertos sacaste, cuántas lecturas por segundo marca el giroscopio y si algún swing no se detectó o se contó doble.

**Seguridad:** usa una correa de muñeca o sujeta firme el celular.

## Estructura

| Archivo | Qué hace |
|---|---|
| `scripts/swing_detector.gd` | Detecta golpes: momento, potencia, derecha/revés |
| `scripts/asistente_calibracion.gd` | Guía de calibración paso a paso |
| `scripts/calibracion.gd` | Guarda y carga la calibración en el celular |
| `scripts/menu.gd` | Menú principal |
| `scripts/laboratorio.gd` | Pantalla del laboratorio y práctica de ritmo |
| `scripts/tenis/tiro.gd` | Trayectoria de la pelota con fórmulas (igual en todos los celulares) |
| `scripts/tenis/partido_tenis.gd` | Reglas del tenis: saque, peloteo, CPU y marcador |
| `scripts/tenis/tenis.gd` | Cancha 3D, sensores y pantalla del partido |
| `scripts/ui.gd` | Estilo común de la interfaz |
| `scripts/tenis/cancha_tenis.gd` | Cancha 3D reutilizable (celular y pantalla) |
| `scripts/red/red.gd` | Conexión al servidor y reloj sincronizado |
| `scripts/red/pantalla.gd` | Pantalla anfitriona: sala, calentamiento y partido |
| `scripts/red/control.gd` | Celular como raqueta: código, swing y vibraciones |
| `server/servidor.js` | Servidor de salas (Node.js) |
| `render.yaml` | Configuración para publicar el servidor en Render |
| `scripts/grafica_swing.gd` | Gráfica en vivo de los sensores |
| `scripts/sonidos.gd` | Sonidos generados por código |
| `tests/prueba_detector.gd` | Pruebas del detector con swings simulados |
| `tests/prueba_tenis.gd` | Pruebas de la física, de partidos simulados y de la dificultad |
| `tests/prueba_red.gd` | Prueba de red: pantalla y celular por el servidor |
| `tests/prueba_extremo.gd` | Partida completa: pantalla real + celular simulado |
| `server/prueba.js` | Pruebas del servidor de salas |
| `.github/workflows/android.yml` | Compila el APK en GitHub |

## Desarrollar en una PC (opcional)

Instala [Godot 4.8](https://godotengine.org/download), abre `project.godot` y edita. Para correr las pruebas:

```
godot --headless --path . --import
godot --headless --path . --script res://tests/prueba_detector.gd
godot --headless --path . --script res://tests/prueba_tenis.gd
```

Pruebas de red (con el servidor corriendo: `cd server && npm install && node servidor.js`):

```
godot --headless --path . --script res://tests/prueba_red.gd -- --servidor=ws://localhost:8080
godot --headless --path . --script res://tests/prueba_extremo.gd -- --servidor=ws://localhost:8080
```

Para probar la pantalla con un servidor local: `godot --path . res://scenes/pantalla.tscn -- --servidor=ws://localhost:8080` (o en la web: `index.html?servidor=ws://localhost:8080`).

La llave `android/debug.keystore` es solo de pruebas (contraseña `android`). Está en el repositorio para que cada APK nuevo se instale encima del anterior. Para publicar en Google Play habrá que usar una llave privada distinta.

## Roadmap

0. Laboratorio de sensores ✔
1. Tenis contra la computadora (local) ✔
2. Pantalla + celulares como raqueta, salas con código, 1 o 2 jugadores ← **estamos aquí**
3. En línea entre casas, partida rápida y modo táctil
4. Bolos y golf (por turnos)
5. Béisbol y tenis de dobles
