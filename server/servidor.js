// Servidor de salas de Deportes Móvil.
//
// Une una PANTALLA (la computadora que muestra el juego y manda en la partida)
// con los CONTROLES (los celulares que hacen de raqueta). No calcula el juego:
// solo crea salas, reenvía mensajes y da la hora para sincronizar relojes.
//
// Mensajes (JSON por WebSocket):
//   pantalla -> {t:"crear"}                         => {t:"sala", codigo}
//   control  -> {t:"unir", codigo, token, nombre}   => {t:"unido", jugador, codigo}
//   cualquiera -> {t:"ping", c}                     => {t:"pong", c, s}  (s = hora del servidor)
//   control  -> {t:"al_host", m}       el servidor entrega a la pantalla {t:"de", jugador, m}
//   pantalla -> {t:"para", jugador, m} entrega m al control (jugador 0 = a todos)
//   avisos: {t:"control_entra", jugador, nombre}, {t:"control_sale", jugador}, {t:"host_sale"}

const http = require("http");
const { WebSocketServer } = require("ws");

const LETRAS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // sin O/0 ni I/1
const MAX_CONTROLES = 4;
const VIDA_SALA_SIN_HOST_MS = 60 * 1000;

const salas = new Map(); // codigo -> sala

function ahora() {
  return Date.now() / 1000;
}

function nuevoCodigo() {
  for (let intento = 0; intento < 1000; intento++) {
    let c = "";
    for (let i = 0; i < 4; i++) c += LETRAS[Math.floor(Math.random() * LETRAS.length)];
    if (!salas.has(c)) return c;
  }
  throw new Error("sin códigos libres");
}

function enviar(ws, m) {
  if (ws && ws.readyState === 1) ws.send(JSON.stringify(m));
}

function crearServidor() {
  const httpServer = http.createServer((req, res) => {
    // Responde a la revisión de salud de Render y sirve para "despertar" el servidor.
    res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8", "Access-Control-Allow-Origin": "*" });
    res.end("Deportes Móvil: servidor de salas activo. Salas: " + salas.size);
  });
  const wss = new WebSocketServer({ server: httpServer });

  wss.on("connection", (ws) => {
    ws.rol = null; // "pantalla" | "control"
    ws.sala = null;
    ws.jugador = 0;
    ws.vivo = true;
    ws.on("pong", () => (ws.vivo = true));

    ws.on("message", (datos) => {
      let m;
      try {
        m = JSON.parse(datos.toString());
      } catch {
        return;
      }
      if (!m || typeof m.t !== "string") return;
      manejar(ws, m);
    });

    ws.on("close", () => salir(ws));
  });

  // Detecta conexiones muertas (celular sin señal, pestaña cerrada).
  const latido = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.vivo) {
        ws.terminate();
        continue;
      }
      ws.vivo = false;
      ws.ping();
    }
    // Borra salas cuya pantalla se fue hace rato.
    const t = Date.now();
    for (const [codigo, sala] of salas) {
      if (!sala.host && t - sala.sinHostDesde > VIDA_SALA_SIN_HOST_MS) salas.delete(codigo);
    }
  }, 15000);
  wss.on("close", () => clearInterval(latido));

  return httpServer;
}

function manejar(ws, m) {
  switch (m.t) {
    case "ping":
      enviar(ws, { t: "pong", c: m.c, s: ahora() });
      break;

    case "crear": {
      if (ws.sala) salir(ws);
      const codigo = nuevoCodigo();
      salas.set(codigo, { codigo, host: ws, controles: new Map(), tokens: new Map(), sinHostDesde: 0 });
      ws.rol = "pantalla";
      ws.sala = codigo;
      enviar(ws, { t: "sala", codigo });
      console.log("Sala creada: " + codigo);
      break;
    }

    case "unir": {
      const codigo = String(m.codigo || "").trim().toUpperCase();
      const sala = salas.get(codigo);
      if (!sala || !sala.host) {
        enviar(ws, { t: "error", msg: "No existe la sala " + codigo + ". Revisa el código en la pantalla." });
        return;
      }
      const token = String(m.token || "");
      // Si el celular ya estaba en la sala (se reconecta), recupera su número.
      let jugador = token && sala.tokens.get(token);
      if (jugador && sala.controles.has(jugador)) {
        const viejo = sala.controles.get(jugador);
        if (viejo !== ws) {
          viejo.sala = null;
          viejo.close();
        }
      }
      if (!jugador) {
        for (let n = 1; n <= MAX_CONTROLES; n++) {
          if (!sala.controles.has(n)) {
            jugador = n;
            break;
          }
        }
      }
      if (!jugador) {
        enviar(ws, { t: "error", msg: "La sala está llena." });
        return;
      }
      if (ws.sala) salir(ws);
      ws.rol = "control";
      ws.sala = codigo;
      ws.jugador = jugador;
      sala.controles.set(jugador, ws);
      if (token) sala.tokens.set(token, jugador);
      enviar(ws, { t: "unido", jugador, codigo });
      enviar(sala.host, { t: "control_entra", jugador, nombre: String(m.nombre || "") });
      break;
    }

    case "al_host": {
      const sala = salas.get(ws.sala);
      if (ws.rol === "control" && sala) enviar(sala.host, { t: "de", jugador: ws.jugador, m: m.m });
      break;
    }

    case "para": {
      const sala = salas.get(ws.sala);
      if (ws.rol !== "pantalla" || !sala) return;
      const n = Number(m.jugador) || 0;
      if (n === 0) {
        for (const c of sala.controles.values()) enviar(c, m.m);
      } else {
        enviar(sala.controles.get(n), m.m);
      }
      break;
    }
  }
}

function salir(ws) {
  const sala = salas.get(ws.sala);
  ws.sala = null;
  if (!sala) return;
  if (ws.rol === "pantalla" && sala.host === ws) {
    for (const c of sala.controles.values()) {
      enviar(c, { t: "host_sale" });
      c.sala = null;
    }
    salas.delete(sala.codigo);
  } else if (ws.rol === "control" && sala.controles.get(ws.jugador) === ws) {
    sala.controles.delete(ws.jugador);
    enviar(sala.host, { t: "control_sale", jugador: ws.jugador });
  }
}

module.exports = { crearServidor, salas };

if (require.main === module) {
  const puerto = Number(process.env.PORT) || 8080;
  crearServidor().listen(puerto, () => console.log("Servidor de salas escuchando en el puerto " + puerto));
}
