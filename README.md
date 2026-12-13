# Deportes Móvil

Juego de deportes para Android en el que **tu celular es la raqueta o el bat**: el giroscopio y el acelerómetro detectan el swing. Se juega en línea, cada quien desde su casa.

Hecho con **Godot 4.8** (GDScript). Gratis y sin anuncios.

## Estado: Fase 0, laboratorio de swing

Antes de hacer el juego hay que comprobar que el celular detecte bien los golpes. Esta versión trae:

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
| `scripts/main.gd` | Pantalla del laboratorio y práctica de ritmo |
| `scripts/grafica_swing.gd` | Gráfica en vivo de los sensores |
| `scripts/sonidos.gd` | Sonidos generados por código |
| `tests/prueba_detector.gd` | Pruebas automáticas con swings simulados |
| `.github/workflows/android.yml` | Compila el APK en GitHub |

## Desarrollar en una PC (opcional)

Instala [Godot 4.8](https://godotengine.org/download), abre `project.godot` y edita. Para correr las pruebas:

```
godot --headless --path . --import
godot --headless --path . --script res://tests/prueba_detector.gd
```

La llave `android/debug.keystore` es solo de pruebas (contraseña `android`). Está en el repositorio para que cada APK nuevo se instale encima del anterior. Para publicar en Google Play habrá que usar una llave privada distinta.

## Roadmap

0. Laboratorio de sensores ← **estamos aquí**
1. Tenis contra la computadora (local)
2. Tenis 1 vs 1 en línea: servidor Node.js en Render y salas con código
3. Pulido: reconexión, partida rápida, segunda pantalla opcional
4. Bolos y golf (por turnos)
5. Béisbol y tenis de dobles
