// Pruebas del contrato con la app. Necesitan una base PostgreSQL vacía en TEST_DATABASE_URL.
// Si no se define, se omiten (las pruebas reales corren con scripts/test-local.sh).
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import pg from 'pg';
import { createApp, BASE } from '../src/app.js';
import { createSocialVerifier } from '../src/social.js';
import { EN } from '../src/idioma.js';
import { createAppleRevoker } from '../src/apple.js';

const DB = process.env.TEST_DATABASE_URL;
const skip = !DB && 'TEST_DATABASE_URL no definido';

let pool, server, url, imagesDir;
const revocados = [];
const avisos = []; // notificaciones que se habrían mandado por FCM

// Proveedores falsos: una llave RSA de prueba hace de Google y Facebook.
const { privateKey, publicKey } = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk = { ...publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256', use: 'sig' };
const GOOGLE_AUD = 'cliente-ios.apps.googleusercontent.com';
const APPLE_AUD = 'com.inovaweb.DronePolice';
const FB_AUD = '1808759749453243';
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
function firmar(claims, { llave = privateKey, kid = 'k1' } = {}) {
  const h = b64({ alg: 'RS256', kid, typ: 'JWT' });
  const p = b64({ iat: Math.floor(Date.now() / 1000), exp: Math.floor(Date.now() / 1000) + 3600, ...claims });
  return `${h}.${p}.${crypto.sign('RSA-SHA256', Buffer.from(`${h}.${p}`), llave).toString('base64url')}`;
}
const tokenGoogle = (c) => firmar({ iss: 'https://accounts.google.com', aud: GOOGLE_AUD, ...c });
const tokenFacebook = (c) => firmar({ iss: 'https://www.facebook.com', aud: FB_AUD, ...c });
const sha256hex = (s) => crypto.createHash('sha256').update(s).digest('hex');
const tokenApple = (c) => firmar({ iss: 'https://appleid.apple.com', aud: APPLE_AUD, ...c });
// Correo de prueba: guarda lo enviado en lugar de mandarlo.
const enviados = [];
const mailer = { enabled: true, send: async (m) => { enviados.push(m); } };
const ultimoCodigo = (to) => [...enviados].reverse().find((m) => m.to === to)?.subject.match(/\d{6}/)?.[0];
const boot = 'Basic ' + Buffer.from('start@dronpolice.com:tok_1234567890').toString('base64');
const basic = (u, p) => 'Basic ' + Buffer.from(`${u}:${p}`).toString('base64');
const md5 = (s) => crypto.createHash('md5').update(s).digest('hex');

async function call(route, body = {}, auth = boot) {
  const res = await fetch(url + BASE + route, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Accept: 'application/json', Authorization: auth },
    body: JSON.stringify(body),
  });
  return { status: res.status, body: await res.json() };
}

before(async () => {
  if (skip) return;
  pool = new pg.Pool({ connectionString: DB });
  await pool.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
  await pool.query(fs.readFileSync(new URL('../src/schema.sql', import.meta.url), 'utf8'));
  const app = createApp({
    pool,
    config: {
      publicUrl: 'http://test', imagesDir: (imagesDir = fs.mkdtempSync(path.join(os.tmpdir(), 'dp-'))),
      bootstrapUser: 'start@dronpolice.com', bootstrapToken: 'tok_1234567890',
      loginLimit: 1000, // el límite real (30 cada 15 min) lo agotarían las pruebas
    },
    mailer,
    enviarAlerta: async (tokens, msg) => { avisos.push({ tokens, ...msg }); return tokens.length; },
    verificarSocial: createSocialVerifier({
      googleClientIds: [GOOGLE_AUD], facebookAppIds: [FB_AUD], appleBundleIds: [APPLE_AUD],
      fetchJwks: async () => ({ keys: [jwk] }),
    }),
    appleRevoker: { enabled: true, revocar: async (code) => { revocados.push(code); } },
  });
  await new Promise((r) => { server = app.listen(0, r); });
  url = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  if (skip) return;
  server.close();
  await pool.end();
});

const loc = { fecha: '2026-11-28', latitud: 19.04, longitud: -98.2 };
let ana, beto; // { auth, qr }

test('registro con correo exige confirmar el correo antes de entrar', { skip }, async () => {
  const datos = {
    email: 'ana@example.com', password: 'secreta1', nombre: 'Ana', apePaterno: 'López', apeMaterno: 'Ruiz',
    numCel: '2221234567', idSocial: 'ana@example.com', social: '', imei: 'IMEI-ANA', ...loc,
  };
  const r = await call('/registro', datos);
  assert.equal(r.body.estatus, 1);
  assert.equal(r.body.verificacionPendiente, true);
  assert.equal(r.body.token, undefined, 'sin sesión hasta confirmar el correo');
  assert.equal(r.body.error, undefined, 'RegisterResponse falla si `error` viene con valor');
  const codigo1 = ultimoCodigo('ana@example.com');
  assert.match(codigo1, /^\d{6}$/);

  // Con la contraseña correcta pero sin confirmar: 403 y no da sesión.
  const sinConfirmar = await call('/acceso', { email: 'ana@example.com', password: md5('secreta1'), imei: 'IMEI-ANA', ...loc });
  assert.equal(sinConfirmar.status, 403);
  assert.equal(sinConfirmar.body.verificacionPendiente, true);
  assert.equal(sinConfirmar.body.token, undefined);
  assert.equal(enviados.filter((m) => m.to === 'ana@example.com').length, 1, 'no reenvía antes de un minuto');

  // Si alguien registra el mismo correo sin confirmar, se reemplaza y llega otro código.
  const otra = await call('/registro', { ...datos, password: 'secreta2' });
  assert.equal(otra.body.verificacionPendiente, true);
  const codigo = ultimoCodigo('ana@example.com');
  assert.equal(enviados.filter((m) => m.to === 'ana@example.com').length, 2);

  const mal = await call('/verificarCorreo', { email: 'ana@example.com', codigo: codigo === '000000' ? '111111' : '000000' });
  assert.equal(mal.body.estatus, 0);
  if (codigo1 !== codigo) {
    const viejo = await call('/verificarCorreo', { email: 'ana@example.com', codigo: codigo1 });
    assert.equal(viejo.body.estatus, 0, 'el código anterior ya no sirve');
  }

  const bien = await call('/verificarCorreo', { email: 'ANA@example.com', codigo, imei: 'IMEI-ANA' });
  assert.equal(bien.body.estatus, 1);
  assert.equal(typeof bien.body.token, 'string');
  assert.equal(bien.body.nombre, 'Ana López Ruiz');

  const otraVez = await call('/verificarCorreo', { email: 'ana@example.com', codigo });
  assert.equal(otraVez.body.estatus, 0, 'el código es de un solo uso');

  const dup = await call('/registro', { email: 'ANA@example.com', password: 'otra123', idSocial: 'x', ...loc });
  assert.equal(dup.body.estatus, 0, 'ya confirmado: no se puede volver a registrar');

  const viejaClave = await call('/acceso', { email: 'ana@example.com', password: md5('secreta1'), imei: 'IMEI-ANA', ...loc });
  assert.equal(viejaClave.body.estatus, 0, 'vale la contraseña del último registro');

  const login = await call('/acceso', { email: 'ana@example.com', password: md5('secreta2'), imei: 'IMEI-ANA', ...loc });
  assert.equal(login.body.estatus, 1);
  assert.equal(login.body.nombre, 'Ana López Ruiz');
  ana = { auth: basic('ana@example.com', login.body.token) };

  // La sesión de la verificación sigue viva (varios dispositivos).
  const qr = await call('/generarCodigo', loc, basic('ana@example.com', bien.body.token));
  assert.equal(qr.body.estatus, 0);
});

test('verificación: intentos máximos y reenvío sin revelar cuentas', { skip }, async () => {
  await call('/registro', { email: 'eva@example.com', password: 'secreta1', nombre: 'Eva', idSocial: 'eva@example.com', ...loc });
  const codigo = ultimoCodigo('eva@example.com');
  const otro = codigo === '123456' ? '654321' : '123456';
  for (let i = 0; i < 5; i++) await call('/verificarCorreo', { email: 'eva@example.com', codigo: otro });
  const bloqueado = await call('/verificarCorreo', { email: 'eva@example.com', codigo });
  assert.equal(bloqueado.body.estatus, 0, 'tras 5 intentos fallidos ni el bueno sirve');

  // Reenvío: misma respuesta para un correo que no existe; no reenvía antes de un minuto.
  assert.equal((await call('/reenviarCodigo', { email: 'nadie@example.com' })).body.estatus, 1);
  const antes = enviados.length;
  assert.equal((await call('/reenviarCodigo', { email: 'eva@example.com' })).body.estatus, 1);
  assert.equal(enviados.length, antes);
  await pool.query("UPDATE verificaciones_correo SET enviado = now() - interval '2 minutes'");
  await call('/reenviarCodigo', { email: 'eva@example.com' });
  const nuevo = ultimoCodigo('eva@example.com');
  assert.equal(enviados.length, antes + 1);
  assert.equal((await call('/verificarCorreo', { email: 'eva@example.com', codigo: nuevo })).body.estatus, 1);
});

test('un código vencido no sirve', { skip }, async () => {
  await call('/registro', { email: 'leo@example.com', password: 'secreta1', idSocial: 'leo@example.com', ...loc });
  const codigo = ultimoCodigo('leo@example.com');
  await pool.query("UPDATE verificaciones_correo SET expira = now() - interval '1 minute'");
  assert.equal((await call('/verificarCorreo', { email: 'leo@example.com', codigo })).body.estatus, 0);
});

test('registro social crea y luego inicia sesión con un token válido', { skip }, async () => {
  const idToken = tokenGoogle({ sub: 'G-123', email: 'beto@example.com', email_verified: true, given_name: 'Beto', family_name: 'Díaz' });
  const req = { social: 'google', idToken, imei: 'IMEI-BETO', ...loc };
  const a = await call('/registro', req);
  assert.equal(a.body.estatus, 1);
  assert.equal(a.body.idSocial, 'G-123');
  const b = await call('/registro', req);
  assert.equal(b.body.estatus, 1);
  assert.notEqual(a.body.token, b.body.token);
  const { rows } = await pool.query("SELECT email_verificado, nombre, id_social FROM usuarios WHERE email = 'beto@example.com'");
  assert.equal(rows.length, 1, 'el segundo login no crea otra cuenta');
  assert.equal(rows[0].email_verificado, true, 'Google confirmó el correo');
  assert.equal(rows[0].nombre, 'Beto');
  beto = { auth: basic('G-123', b.body.token) };
});

test('login social rechaza tokens falsos, ajenos o vencidos', { skip }, async () => {
  const base = { social: 'google', ...loc };
  // Sin token: lo que hacía la app vieja (y lo que haría un atacante con el correo de otro).
  const sinToken = await call('/registro', { ...base, idSocial: 'G-999', email: 'ana@example.com' });
  assert.equal(sinToken.status, 401);
  assert.equal(sinToken.body.token, undefined);

  const otraLlave = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey;
  const falso = firmar({ iss: 'https://accounts.google.com', aud: GOOGLE_AUD, sub: 'X', email: 'ana@example.com', email_verified: true }, { llave: otraLlave });
  assert.equal((await call('/registro', { ...base, idToken: falso })).status, 401, 'firma de otra llave');

  const ajeno = firmar({ iss: 'https://accounts.google.com', aud: 'otra-app', sub: 'X', email: 'ana@example.com', email_verified: true });
  assert.equal((await call('/registro', { ...base, idToken: ajeno })).status, 401, 'token emitido para otra app');

  const vencido = tokenGoogle({ sub: 'X', email: 'ana@example.com', email_verified: true, exp: Math.floor(Date.now() / 1000) - 600 });
  assert.equal((await call('/registro', { ...base, idToken: vencido })).status, 401, 'token vencido');

  const otroEmisor = firmar({ iss: 'https://evil.example', aud: GOOGLE_AUD, sub: 'X' });
  assert.equal((await call('/registro', { ...base, idToken: otroEmisor })).status, 401, 'otro emisor');

  // Token de Facebook presentado como Google: emisor incorrecto.
  const cruzado = tokenFacebook({ sub: 'X' });
  assert.equal((await call('/registro', { ...base, idToken: cruzado })).status, 401);

  // La cuenta de Ana no ganó sesiones nuevas con ninguno de esos intentos.
  const { rows } = await pool.query(
    "SELECT count(*)::int AS n FROM sesiones s JOIN usuarios u ON u.id = s.usuario_id WHERE u.email = 'ana@example.com'");
  assert.equal(rows[0].n, 2);
});

test('correo de una cuenta existente: sólo se enlaza si el proveedor lo confirmó', { skip }, async () => {
  const sinConfirmar = tokenGoogle({ sub: 'G-ANA', email: 'ana@example.com', email_verified: false });
  const r1 = await call('/registro', { social: 'google', idToken: sinConfirmar, ...loc });
  assert.equal(r1.body.estatus, 0);
  assert.equal(r1.body.token, undefined);

  const confirmado = tokenGoogle({ sub: 'G-ANA', email: 'ana@example.com', email_verified: true });
  const r2 = await call('/registro', { social: 'google', idToken: confirmado, ...loc });
  assert.equal(r2.body.estatus, 1, 'la misma persona (correo confirmado por Google) entra a su cuenta');
  const { rows } = await pool.query("SELECT count(*)::int AS n FROM usuarios WHERE email = 'ana@example.com'");
  assert.equal(rows[0].n, 1);
});

test('Facebook sin correo crea una cuenta propia y el registro con correo no puede fingir red social', { skip }, async () => {
  const fb = await call('/registro', { social: 'facebook', authToken: tokenFacebook({ sub: 'FB-1', given_name: 'Fer' }), ...loc });
  assert.equal(fb.body.estatus, 1);
  assert.equal(fb.body.idSocial, 'FB-1');
  const { rows } = await pool.query("SELECT email, email_verificado FROM usuarios WHERE id_social = 'FB-1'");
  assert.match(rows[0].email, /^facebook-FB-1@/);
  assert.equal(rows[0].email_verificado, false);

  await call('/registro', { email: 'zoe@example.com', password: 'secreta1', social: 'google', idSocial: 'G-777', ...loc });
  const z = await pool.query("SELECT social, id_social FROM usuarios WHERE email = 'zoe@example.com'");
  assert.deepEqual([z.rows[0].social, z.rows[0].id_social], ['', 'zoe@example.com']);
});

test('Sign in with Apple: token válido con nonce, y rechazo sin nonce o con otro nonce', { skip }, async () => {
  const nonce = 'nonce-aleatorio-123';
  const idToken = tokenApple({ sub: 'APL-1', email: 'x1@privaterelay.appleid.com', email_verified: 'true', nonce: sha256hex(nonce) });
  const ok1 = await call('/registro', { social: 'apple', idToken, nonce, nombre: 'Iris', apePaterno: 'Mar', ...loc });
  assert.equal(ok1.body.estatus, 1);
  assert.equal(ok1.body.idSocial, 'APL-1');
  const { rows } = await pool.query("SELECT nombre, ape_paterno, email_verificado FROM usuarios WHERE id_social = 'APL-1'");
  assert.deepEqual([rows[0].nombre, rows[0].ape_paterno, rows[0].email_verificado], ['Iris', 'Mar', true]);

  // Segunda vez Apple ya no manda el nombre: se entra a la misma cuenta.
  const ok2 = await call('/registro', { social: 'apple', idToken, nonce, ...loc });
  assert.equal(ok2.body.estatus, 1);
  assert.deepEqual([ok2.body.nombre, ok2.body.apePaterno, ok2.body.email], ['Iris', 'Mar', 'x1@privaterelay.appleid.com']);
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM usuarios WHERE id_social = 'APL-1'")).rows[0].n, 1);

  assert.equal((await call('/registro', { social: 'apple', idToken, ...loc })).status, 401, 'sin nonce');
  assert.equal((await call('/registro', { social: 'apple', idToken, nonce: 'otro', ...loc })).status, 401, 'nonce distinto');
  const ajeno = firmar({ iss: 'https://appleid.apple.com', aud: 'com.otra.app', sub: 'APL-2', nonce: sha256hex(nonce) });
  assert.equal((await call('/registro', { social: 'apple', idToken: ajeno, nonce, ...loc })).status, 401, 'otra app');
});

test('rechaza credenciales inválidas', { skip }, async () => {
  const r = await call('/obtenerDireccion', loc, basic('ana@example.com', 'token-falso'));
  assert.equal(r.status, 401);
  assert.equal(r.body.estatus, 0);
  const b = await call('/obtenerDireccion', loc); // credencial de arranque no basta
  assert.equal(b.status, 401);
});

test('estados', { skip }, async () => {
  const r = await call('/estados');
  assert.equal(r.body.estatus, 1);
  assert.equal(r.body.estados.length, 32);
  assert.deepEqual(r.body.estados[20], { estadoid: 21, nombre: 'Puebla' });
});

test('registro de dispositivo no borra un token FCM con uno vacío', { skip }, async () => {
  assert.equal((await call('/registroDispositivo', { imei: 'IMEI-BETO', tokenDispositivo: 'fcm-beto', ...loc }, beto.auth)).body.estatus, 1);
  assert.equal((await call('/registroDispositivo', { imei: 'IMEI-BETO', tokenDispositivo: '', ...loc }, beto.auth)).body.estatus, 1);
  const { rows } = await pool.query("SELECT fcm_token FROM dispositivos WHERE imei = 'IMEI-BETO'");
  assert.equal(rows[0].fcm_token, 'fcm-beto');
});

test('direcciones: alta, lista, edición, baja y aislamiento', { skip }, async () => {
  const direccion = { identificador: 'Casa', telefono: '222', referencia: 'Portón negro', calle: 'Reforma', noExt: '10',
    noInt: '', colonia: 'Centro', latitud: 19.04, longitud: -98.2, municipio: 'Puebla', estadoId: 21, cp: '72000', pais: 'México' };
  assert.equal((await call('/agregarDireccion', { ...loc, direccion }, ana.auth)).body.estatus, 1);

  let list = await call('/obtenerDireccion', loc, ana.auth);
  assert.equal(list.body.estatus, 1);
  assert.equal(list.body.direccion.length, 1);
  const d = list.body.direccion[0];
  for (const k of ['identificador', 'cp', 'direccionid']) assert.notEqual(d[k], null, `${k} no puede ser null`);

  const edit = await call('/actualizarDireccion', { ...loc, direccion: { ...direccion, direccionid: d.direccionid, calle: 'Juárez' }, eliminar: false }, ana.auth);
  assert.equal(edit.body.estatus, 1);
  assert.equal((await call('/obtenerDireccion', loc, ana.auth)).body.direccion[0].calle, 'Juárez');

  // Estados Unidos: sin colonia y con ids de estado desde 101.
  const eeuu = { ...direccion, identificador: 'Work', colonia: '', municipio: 'Houston', estadoId: 145, cp: '77002', pais: 'Estados Unidos' };
  assert.equal((await call('/agregarDireccion', { ...loc, direccion: eeuu }, ana.auth)).body.estatus, 1);
  const work = (await call('/obtenerDireccion', loc, ana.auth)).body.direccion[1];
  assert.deepEqual([work.estadoId, work.pais, work.colonia], [145, 'Estados Unidos', '']);
  await call('/actualizarDireccion', { ...loc, direccion: { direccionid: work.direccionid }, eliminar: true }, ana.auth);

  const ajena = await call('/actualizarDireccion', { ...loc, direccion: { direccionid: d.direccionid }, eliminar: true }, beto.auth);
  assert.equal(ajena.body.estatus, 0);
  assert.deepEqual((await call('/obtenerDireccion', loc, beto.auth)).body.direccion, []);

  const del = await call('/actualizarDireccion', { ...loc, direccion: { direccionid: d.direccionid }, eliminar: true }, ana.auth);
  assert.equal(del.body.estatus, 1);
  list = await call('/obtenerDireccion', loc, ana.auth);
  assert.deepEqual(list.body.direccion, []);
});

test('QR y red de miembros en ambos sentidos', { skip }, async () => {
  const qr = await call('/generarCodigo', loc, beto.auth);
  assert.equal(qr.body.estatus, 0, 'la app espera estatus 0 en generarCodigo');
  assert.match(qr.body.qr, /^DP-/);

  const self = await call('/agregarMiembro', { ...loc, qr: (await call('/generarCodigo', loc, ana.auth)).body.qr, tipo: 1 }, ana.auth);
  assert.equal(self.body.estatus, 0);
  assert.equal((await call('/agregarMiembro', { ...loc, qr: 'DP-nope', tipo: 1 }, ana.auth)).body.estatus, 0);

  assert.equal((await call('/agregarMiembro', { ...loc, qr: qr.body.qr, tipo: 2 }, ana.auth)).body.estatus, 1);
  const vecinosAna = await call('/miembrosVecinos', loc, ana.auth);
  assert.deepEqual(vecinosAna.body.miembros.map((m) => m.nombre), ['Beto Díaz']);
  const vecinosBeto = await call('/miembrosVecinos', loc, beto.auth);
  assert.deepEqual(vecinosBeto.body.miembros.map((m) => m.nombre), ['Ana López Ruiz']);
  assert.deepEqual((await call('/miembrosFamiliares', loc, ana.auth)).body.miembros, []);
});

test('botón de pánico y sospechoso con foto', { skip }, async () => {
  const p = await call('/botonPanico', { ...loc, imei: 'IMEI-ANA' }, ana.auth);
  assert.equal(p.body.estatus, 1);

  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), crypto.randomBytes(500)]).toString('base64');
  const s = await call('/botonSospechoso', { ...loc, comentarios: 'Auto rojo', fotografia: jpeg, latitudAlerta: 19.05, longitudAlerta: -98.21 }, ana.auth);
  assert.equal(s.body.estatus, 1);
  const { rows } = await pool.query('SELECT * FROM alertas ORDER BY id');
  assert.equal(rows.length, 2);
  assert.equal(rows[1].comentarios, 'Auto rojo');

  // La foto se descarga con GET y Basic Auth.
  const imgPath = new URL(rows[1].imagen).pathname;
  const img = await fetch(url + imgPath, { headers: { Authorization: beto.auth } });
  assert.equal(img.status, 200);
  assert.equal(Buffer.from(await img.arrayBuffer()).toString('base64'), jpeg);
  assert.equal((await fetch(url + imgPath)).status, 401);
});

test('eliminar miembro quita la relación en ambos sentidos', { skip }, async () => {
  const id = (await call('/miembrosVecinos', loc, ana.auth)).body.miembros[0].id;
  assert.equal((await call('/eliminarMiembro', { ...loc, id }, ana.auth)).body.estatus, 1);
  assert.deepEqual((await call('/miembrosVecinos', loc, beto.auth)).body.miembros, []);
});

test('borrar cuenta: se va todo (sesiones, red, alertas y fotos) y el correo queda libre', { skip }, async () => {
  const idToken = tokenGoogle({ sub: 'G-BORRAR', email: 'borrar@example.com', email_verified: true, given_name: 'Bo' });
  const r = await call('/registro', { social: 'google', idToken, imei: 'IMEI-BORRAR', ...loc });
  const auth = basic('G-BORRAR', r.body.token);
  const id = (await pool.query("SELECT id FROM usuarios WHERE id_social = 'G-BORRAR'")).rows[0].id;
  await call('/agregarMiembro', { ...loc, qr: (await call('/generarCodigo', loc, ana.auth)).body.qr, tipo: 1 }, auth);
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), crypto.randomBytes(500)]).toString('base64');
  await call('/botonSospechoso', { ...loc, comentarios: 'x', fotografia: jpeg }, auth);
  const foto = path.basename((await pool.query('SELECT imagen FROM alertas WHERE usuario_id = $1', [id])).rows[0].imagen);
  assert.ok(fs.existsSync(path.join(imagesDir, foto)));

  assert.equal((await call('/eliminarCuenta', loc, auth)).body.estatus, 1);
  for (const [tabla, col] of [['usuarios', 'id'], ['sesiones', 'usuario_id'], ['dispositivos', 'usuario_id'],
    ['alertas', 'usuario_id'], ['miembros', 'usuario_id'], ['miembros', 'miembro_id']]) {
    const n = (await pool.query(`SELECT count(*)::int AS n FROM ${tabla} WHERE ${col} = $1`, [id])).rows[0].n;
    assert.equal(n, 0, `${tabla}.${col}`);
  }
  assert.equal(fs.existsSync(path.join(imagesDir, foto)), false, 'la foto se borra');
  assert.equal((await call('/eliminarCuenta', loc, auth)).status, 401, 'la sesión ya no sirve');
  // Puede volver a registrarse como cuenta nueva.
  assert.equal((await call('/registro', { social: 'google', idToken, imei: 'IMEI-BORRAR', ...loc })).body.estatus, 1);
});

test('borrar cuenta de Apple pide confirmar con Apple y revoca el acceso', { skip }, async () => {
  const nonce = 'n-borrar';
  const idToken = tokenApple({ sub: 'APL-BORRAR', email: 'b@privaterelay.appleid.com', email_verified: true, nonce: sha256hex(nonce) });
  const r = await call('/registro', { social: 'apple', idToken, nonce, imei: 'IMEI-APL', ...loc });
  const auth = basic('APL-BORRAR', r.body.token);

  const sinCodigo = await call('/eliminarCuenta', loc, auth);
  assert.equal(sinCodigo.status, 409);
  assert.equal(sinCodigo.body.reautenticarApple, true);
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM usuarios WHERE id_social = 'APL-BORRAR'")).rows[0].n, 1);

  assert.equal((await call('/eliminarCuenta', { ...loc, authorizationCode: 'code-123' }, auth)).body.estatus, 1);
  assert.deepEqual(revocados, ['code-123']);
  assert.equal((await pool.query("SELECT count(*)::int AS n FROM usuarios WHERE id_social = 'APL-BORRAR'")).rows[0].n, 0);
});

test('revocación de Apple: client_secret ES256 válido y llamadas a token y revoke', async () => {
  const { privateKey: ec, publicKey: ecPub } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const llamadas = [];
  const fakeFetch = async (u, opts) => {
    const campos = Object.fromEntries(new URLSearchParams(opts.body));
    llamadas.push({ u, campos });
    const cuerpo = u.endsWith('/auth/token') ? JSON.stringify({ refresh_token: 'rt-1', access_token: 'at-1' }) : '';
    return new Response(cuerpo, { status: 200 });
  };
  const rev = createAppleRevoker({ teamId: 'TEAM', keyId: 'KEY1', privateKey: ec.export({ type: 'pkcs8', format: 'pem' }),
    clientId: 'com.inovaweb.DronePolice', fetch: fakeFetch });
  assert.equal(rev.enabled, true);
  await rev.revocar('code-xyz');
  assert.deepEqual(llamadas.map((l) => l.u), ['https://appleid.apple.com/auth/token', 'https://appleid.apple.com/auth/revoke']);
  assert.equal(llamadas[0].campos.code, 'code-xyz');
  assert.deepEqual([llamadas[1].campos.token, llamadas[1].campos.token_type_hint], ['rt-1', 'refresh_token']);
  const [h, p, f] = llamadas[0].campos.client_secret.split('.');
  assert.deepEqual(JSON.parse(Buffer.from(h, 'base64url')), { alg: 'ES256', kid: 'KEY1' });
  const claims = JSON.parse(Buffer.from(p, 'base64url'));
  assert.deepEqual([claims.iss, claims.sub, claims.aud], ['TEAM', 'com.inovaweb.DronePolice', 'https://appleid.apple.com']);
  assert.ok(crypto.verify('SHA256', Buffer.from(`${h}.${p}`), { key: ecPub, dsaEncoding: 'ieee-p1363' }, Buffer.from(f, 'base64url')));
  assert.equal(createAppleRevoker({ teamId: 'T', keyId: '', privateKey: '', clientId: 'x' }).enabled, false);
});

test('páginas públicas: aviso de privacidad y borrar cuenta', { skip }, async () => {
  for (const [ruta, tipo, texto] of [['/privacidad', 'text/html', 'Aviso de privacidad'],
    ['/eliminar-cuenta', 'text/html', 'Borrar mi cuenta'], ['/soporte', 'text/html', '911'],
    ['/privacy', 'text/html', 'Privacy Policy'], ['/delete-account', 'text/html', 'Delete My Account'], ['/support', 'text/html', '911'], ['/estilo.css', 'text/css', '--marino']]) {
    const res = await fetch(url + ruta);
    assert.equal(res.status, 200, ruta);
    assert.match(res.headers.get('content-type'), new RegExp(tipo));
    assert.ok((await res.text()).includes(texto), ruta);
  }
});

test('todos los mensajes de error tienen traducción al inglés', () => {
  const fuente = fs.readFileSync(new URL('../src/app.js', import.meta.url), 'utf8');
  const mensajes = [...fuente.matchAll(/(?:fail\(_?res, |traducir\()'([^']+)'/g)].map((m) => m[1]);
  assert.ok(mensajes.length > 25);
  assert.deepEqual(mensajes.filter((m) => !EN[m]), []);
});

test('idioma: errores, correo y notificaciones salen en inglés sólo para quien lo pide', { skip }, async () => {
  const datos = { email: 'john@example.com', password: 'secret1', nombre: 'John', apePaterno: 'Smith', numCel: '5551234567', social: '' };
  const mal = { email: datos.email, password: md5('otra') };
  assert.equal((await call('/acceso', { ...mal, idioma: 'en' })).body.error, 'Incorrect email or password');
  assert.equal((await call('/acceso', mal)).body.error, 'Usuario o contraseña incorrectos');

  await call('/registro', { ...datos, idioma: 'en' });
  const correo = enviados.at(-1);
  assert.match(correo.subject, /^\d{6} is your Ciudadano Vigilante code$/);
  assert.match(correo.text, /Hi John,/);
  assert.doesNotMatch(correo.html, /código|Escríbelo/);
  const john = (await call('/verificarCorreo', { email: datos.email, codigo: ultimoCodigo(datos.email), imei: 'IPHONE-EN', idioma: 'en' })).body;
  const auth = basic(datos.email, john.token);
  await call('/registroDispositivo', { imei: 'IPHONE-EN', tokenDispositivo: 'fcm-en', idioma: 'en' }, auth);

  // Una persona que manda la alerta y dos que la reciben: una en inglés y otra con la app 5.0, que no manda idioma.
  const nueva = async (email, imei, token) => {
    await call('/registro', { ...datos, email, nombre: 'Luz', apePaterno: 'Paz' });
    const r = (await call('/verificarCorreo', { email, codigo: ultimoCodigo(email), imei })).body;
    const a = basic(email, r.token);
    if (token) await call('/registroDispositivo', { imei, tokenDispositivo: token }, a);
    return a;
  };
  const luz = await nueva('luz.idioma@example.com', 'IMEI-LUZ');
  const eva = await nueva('eva.idioma@example.com', 'IMEI-EVA', 'fcm-es');
  const { qr } = (await call('/generarCodigo', {}, luz)).body;
  for (const a of [auth, eva]) assert.deepEqual((await call('/agregarMiembro', { qr, tipo: 2 }, a)).body, { estatus: 1 });

  avisos.length = 0;
  const r = await call('/botonPanico', { latitud: 19, longitud: -98 }, luz);
  assert.equal(r.body.notificados, 2);
  const por = Object.fromEntries(avisos.map((a) => [a.tokens.join(), a]));
  assert.deepEqual([por['fcm-en'].title, por['fcm-en'].body, por['fcm-en'].data.titulo], ['Panic button!', 'Luz Paz needs help', 'Panic button!']);
  assert.deepEqual([por['fcm-es'].title, por['fcm-es'].body], ['¡Botón de pánico!', 'Luz Paz necesita ayuda']);

  // Si cambia el idioma del teléfono, las siguientes alertas llegan en el nuevo.
  await call('/registroDispositivo', { imei: 'IPHONE-EN', tokenDispositivo: 'fcm-en', idioma: 'es' }, auth);
  avisos.length = 0;
  await call('/botonPanico', { latitud: 19, longitud: -98 }, luz);
  assert.deepEqual(avisos.map((a) => a.tokens.length), [2]);
});
