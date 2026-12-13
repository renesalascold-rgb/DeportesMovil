// Pruebas del servidor de salas. Ejecutar: node prueba.js
const assert = require("assert");
const WebSocket = require("ws");
const { crearServidor } = require("./servidor");

function cliente(puerto) {
  return new Promise((ok) => {
    const ws = new WebSocket("ws://localhost:" + puerto);
    ws.buzon = [];
    ws.esperas = [];
    ws.on("message", (d) => {
      const m = JSON.parse(d.toString());
      const i = ws.esperas.findIndex((e) => e.tipo === m.t);
      if (i >= 0) ws.esperas.splice(i, 1)[0].ok(m);
      else ws.buzon.push(m);
    });
    ws.mandar = (m) => ws.send(JSON.stringify(m));
    ws.esperar = (tipo) =>
      new Promise((ok, mal) => {
        const i = ws.buzon.findIndex((m) => m.t === tipo);
        if (i >= 0) return ok(ws.buzon.splice(i, 1)[0]);
        ws.esperas.push({ tipo, ok });
        setTimeout(() => mal(new Error("no llegó " + tipo)), 2000);
      });
    ws.on("open", () => ok(ws));
  });
}

(async () => {
  const servidor = crearServidor();
  await new Promise((ok) => servidor.listen(0, ok));
  const puerto = servidor.address().port;
  let pruebas = 0;
  const ok = (texto) => {
    pruebas++;
    console.log("  ok    " + texto);
  };

  const pantalla = await cliente(puerto);
  pantalla.mandar({ t: "crear" });
  const { codigo } = await pantalla.esperar("sala");
  assert.match(codigo, /^[A-HJ-NP-Z2-9]{4}$/);
  ok("la pantalla crea la sala " + codigo);

  const cel1 = await cliente(puerto);
  cel1.mandar({ t: "unir", codigo: codigo.toLowerCase(), token: "abc", nombre: "René" });
  assert.strictEqual((await cel1.esperar("unido")).jugador, 1);
  assert.strictEqual((await pantalla.esperar("control_entra")).jugador, 1);
  ok("el celular 1 entra con el código (aunque sea en minúsculas)");

  const cel2 = await cliente(puerto);
  cel2.mandar({ t: "unir", codigo, token: "xyz" });
  assert.strictEqual((await cel2.esperar("unido")).jugador, 2);
  await pantalla.esperar("control_entra");
  ok("el celular 2 es el jugador 2");

  const malo = await cliente(puerto);
  malo.mandar({ t: "unir", codigo: "ZZZZ" });
  assert.ok((await malo.esperar("error")).msg.includes("No existe"));
  ok("un código equivocado da un error claro");

  cel2.mandar({ t: "al_host", m: { t: "swing", power: 0.7 } });
  const de = await pantalla.esperar("de");
  assert.strictEqual(de.jugador, 2);
  assert.strictEqual(de.m.power, 0.7);
  ok("el swing del celular 2 llega a la pantalla");

  pantalla.mandar({ t: "para", jugador: 1, m: { t: "vibrar", ms: 60 } });
  assert.strictEqual((await cel1.esperar("vibrar")).ms, 60);
  pantalla.mandar({ t: "para", jugador: 0, m: { t: "marcador", texto: "15-0" } });
  await cel1.esperar("marcador");
  await cel2.esperar("marcador");
  ok("la pantalla manda a un celular o a todos");

  const antes = Date.now() / 1000;
  cel1.mandar({ t: "ping", c: 123 });
  const pong = await cel1.esperar("pong");
  assert.strictEqual(pong.c, 123);
  assert.ok(Math.abs(pong.s - antes) < 1);
  ok("ping/pong da la hora del servidor");

  // Reconexión: el celular 1 se cae y vuelve con el mismo token.
  cel1.close();
  assert.strictEqual((await pantalla.esperar("control_sale")).jugador, 1);
  const cel1b = await cliente(puerto);
  cel1b.mandar({ t: "unir", codigo, token: "abc" });
  assert.strictEqual((await cel1b.esperar("unido")).jugador, 1);
  ok("al reconectarse recupera su número de jugador");

  pantalla.close();
  await cel1b.esperar("host_sale");
  await cel2.esperar("host_sale");
  ok("si se cierra la pantalla, los celulares se enteran");

  console.log("RESULTADO: OK (" + pruebas + " pruebas)");
  process.exit(0);
})().catch((e) => {
  console.log("  FALLO " + e.message);
  console.log("RESULTADO: FALLO");
  process.exit(1);
});
