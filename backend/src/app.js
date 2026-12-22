// API de DronePolice. Reproduce el contrato del backend original (dronpolice-core) que consume la app iOS:
// todo es POST JSON con Basic Auth, y cada respuesta trae `estatus` (1 = éxito) y `error`.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import express from 'express';
import bcrypt from 'bcryptjs';
import rateLimit from 'express-rate-limit';
import { ESTADOS } from './estados.js';
import { sendAlert, pushEnabled } from './push.js';
import { idiomaDe, traducir, textoAlerta } from './idioma.js';
import { correoVerificacion } from './mail.js';
import { TokenInvalido } from './social.js';

export const BASE = '/dronpolice-core/secured/dronpoliceService';

const sha256 = (s) => crypto.createHash('sha256').update(s).digest('hex');
const md5 = (s) => crypto.createHash('md5').update(s).digest('hex');
const newToken = () => crypto.randomBytes(32).toString('hex');
const newQr = () => 'DP-' + crypto.randomBytes(12).toString('hex');
const str = (v) => (v == null ? '' : String(v).trim());
const num = (v) => (v === '' || v == null || Number.isNaN(Number(v)) ? null : Number(v));
// El mensaje se escribe en español y sale en el idioma que pidió la app.
const fail = (res, error, status = 200) =>
  res.status(status).json({ estatus: 0, error: traducir(error, idiomaDe(res.req.body)) });
const ok = (res, extra = {}) => res.json({ estatus: 1, ...extra });

function safeEqual(a, b) {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

function parseBasic(req) {
  const h = req.get('authorization') || '';
  if (!h.startsWith('Basic ')) return null;
  const raw = Buffer.from(h.slice(6), 'base64').toString('utf8');
  const i = raw.indexOf(':');
  if (i < 0) return null;
  return { user: raw.slice(0, i), pass: raw.slice(i + 1) };
}

export function createApp({
  pool, config, mailer = { enabled: false, send: async () => {} },
  enviarAlerta = sendAlert,
  verificarSocial = async () => { throw new TokenInvalido('Inicio de sesión social no configurado'); },
  appleRevoker = { enabled: false },
}) {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', 'loopback');
  // La foto del sospechoso llega en base64 dentro del JSON.
  app.use(express.json({ limit: '15mb' }));

  const imagesDir = config.imagesDir;
  fs.mkdirSync(imagesDir, { recursive: true });

  app.get('/dronpolice-core/health', async (_req, res) => {
    try {
      await pool.query('SELECT 1');
      res.json({ ok: true, push: pushEnabled(), mail: mailer.enabled });
    } catch {
      res.status(503).json({ ok: false });
    }
  });

  // --- Autenticación -------------------------------------------------------
  // Antes del login la app manda una credencial fija de arranque (va incluida en la app,
  // no es secreta); sólo da acceso a login, registro y catálogo de estados.
  async function findSessionUser(cred) {
    if (!cred) return null;
    const { rows } = await pool.query(
      `SELECT u.* FROM sesiones s JOIN usuarios u ON u.id = s.usuario_id
       WHERE s.token_hash = $1 AND (u.id_social = $2 OR lower(u.email) = lower($2))`,
      [sha256(cred.pass), cred.user],
    );
    return rows[0] || null;
  }

  const isBootstrap = (cred) =>
    cred && cred.user === config.bootstrapUser && safeEqual(cred.pass, config.bootstrapToken);

  const publicAuth = async (req, res, next) => {
    const cred = parseBasic(req);
    if (isBootstrap(cred) || (await findSessionUser(cred))) return next();
    return fail(res, 'Credenciales inválidas', 401);
  };

  const userAuth = async (req, res, next) => {
    const user = await findSessionUser(parseBasic(req));
    if (!user) return fail(res, 'Tu sesión no es válida, vuelve a iniciar sesión', 401);
    req.user = user;
    // La app manda su ubicación en cada petición: guardamos la última conocida.
    const lat = num(req.body?.latitud);
    const lng = num(req.body?.longitud);
    // (0, 0) significa "sin ubicación" en la app; no pisa la última conocida.
    if (lat !== null && lng !== null && !(lat === 0 && lng === 0)) {
      pool.query('UPDATE usuarios SET ultima_latitud = $1, ultima_longitud = $2 WHERE id = $3', [lat, lng, user.id])
        .catch((e) => console.error('[ubicacion]', e.message));
    }
    next();
  };

  const loginLimiter = rateLimit({ windowMs: 15 * 60 * 1000, limit: config.loginLimit ?? 30, standardHeaders: true, legacyHeaders: false,
    handler: (_req, res) => fail(res, 'Demasiados intentos, espera unos minutos', 429) });

  const r = express.Router();
  const wrap = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

  // --- Acceso y registro -----------------------------------------------------
  r.post('/acceso', loginLimiter, publicAuth, wrap(async (req, res) => {
    const email = str(req.body.email);
    const passwordMd5 = str(req.body.password).toLowerCase();
    const { rows } = await pool.query('SELECT * FROM usuarios WHERE lower(email) = lower($1)', [email]);
    const user = rows[0];
    if (!user || !user.password_hash || !(await bcrypt.compare(passwordMd5, user.password_hash))) {
      return fail(res, 'Usuario o contraseña incorrectos');
    }
    if (!user.email_verificado) {
      // Si el último código se mandó hace más de un minuto, se manda otro para que no se quede atorado.
      await enviarCodigo(user, { soloSiPasoUnMinuto: true, idioma: idiomaDe(req.body) }).catch((e) => console.error('[mail]', e.message));
      return res.status(403).json({
        estatus: 0, verificacionPendiente: true,
        error: traducir('Confirma tu correo: escribe el código que te enviamos.', idiomaDe(req.body)),
      });
    }
    const token = await newSession(user.id);
    await registerImei(user.id, req.body.imei, idiomaDe(req.body));
    ok(res, { token, nombre: [user.nombre, user.ape_paterno, user.ape_materno].filter(Boolean).join(' ') });
  }));

  r.post('/registro', loginLimiter, publicAuth, wrap(async (req, res) => {
    const b = req.body;
    const email = str(b.email);
    const password = typeof b.password === 'string' ? b.password : '';
    const social = str(b.social);

    const perfil = [str(b.nombre), str(b.apePaterno), str(b.apeMaterno), str(b.numCel)];

    if (password) {
      if (!email) return fail(res, 'El correo es obligatorio');
      // Registro con correo y contraseña (la app manda la contraseña en claro aquí y en MD5 al iniciar sesión).
      if (password.length < 6) return fail(res, 'La contraseña debe tener al menos 6 caracteres');
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return fail(res, 'Revisa el correo electrónico');
      if (!mailer.enabled) return fail(res, 'Por ahora no podemos enviar correos de verificación. Intenta más tarde.', 503);
      const exists = await pool.query('SELECT id, email_verificado FROM usuarios WHERE lower(email) = lower($1)', [email]);
      const hash = await bcrypt.hash(md5(password), 10);
      let user;
      if (exists.rowCount && exists.rows[0].email_verificado) {
        return fail(res, 'El correo ya está registrado');
      } else if (exists.rowCount) {
        // Cuenta sin confirmar (quizá la registró alguien más con este correo): se reemplaza y sólo
        // se activa con el código que llega al correo.
        const { rows } = await pool.query(
          `UPDATE usuarios SET password_hash=$2, nombre=$3, ape_paterno=$4, ape_materno=$5, num_cel=$6, actualizado=now()
           WHERE id=$1 RETURNING id, nombre`,
          [exists.rows[0].id, hash, ...perfil],
        );
        user = { ...rows[0], email };
        await pool.query('DELETE FROM sesiones WHERE usuario_id = $1', [user.id]);
      } else {
        const { rows } = await pool.query(
          `INSERT INTO usuarios (email, password_hash, nombre, ape_paterno, ape_materno, num_cel, id_social, social, qr, email_verificado)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,FALSE) RETURNING id, nombre`,
          // Cuenta de correo: nunca toma el `social`/`idSocial` que mande la app.
          [email, hash, ...perfil, email, '', newQr()],
        );
        user = { ...rows[0], email };
      }
      await enviarCodigo(user, { idioma: idiomaDe(b) });
      // Sin sesión: se entra hasta confirmar el correo con /verificarCorreo.
      return ok(res, { verificacionPendiente: true });
    }

    // Registro / acceso con Google, Facebook o Apple. Sólo se confía en el id y el correo que vienen dentro del
    // token firmado por el proveedor (`idToken` de Google, `authToken` de Limited Login de Facebook);
    // lo que mande la app aparte se ignora.
    if (!['google', 'facebook', 'apple'].includes(social)) return fail(res, 'Faltan datos de la red social');
    let ident;
    try {
      ident = await verificarSocial(social, social === 'facebook' ? b.authToken : b.idToken, { nonce: str(b.nonce) });
    } catch (e) {
      if (!(e instanceof TokenInvalido)) throw e;
      return fail(res, 'No pudimos confirmar tu cuenta. Actualiza la app e intenta de nuevo.', 401);
    }
    const sub = ident.sub;
    const correo = ident.email || `${social}-${ident.sub}@sin-correo.ciudadanovigilante`;
    const perfilSocial = [ident.nombre || str(b.nombre), ident.apellido || str(b.apePaterno), str(b.apeMaterno), str(b.numCel)];

    // 1) Misma cuenta social; 2) si el proveedor confirma el correo, la cuenta con ese correo.
    const found = await pool.query(
      `SELECT id FROM usuarios
       WHERE (social = $1 AND id_social = $2) OR ($3 AND lower(email) = lower($4))
       ORDER BY (social = $1 AND id_social = $2) DESC LIMIT 1`,
      [social, sub, ident.emailVerificado, correo],
    );
    let userId;
    if (found.rowCount) {
      userId = found.rows[0].id;
      await pool.query(
        `UPDATE usuarios SET id_social = $1, social = $2, email_verificado = email_verificado OR $3, actualizado = now()
         WHERE id = $4`,
        [sub, social, ident.emailVerificado, userId],
      );
    } else {
      const choque = await pool.query('SELECT 1 FROM usuarios WHERE lower(email) = lower($1)', [correo]);
      if (choque.rowCount) {
        // El correo existe pero el proveedor no lo confirmó: no se enlaza para no regalar la cuenta.
        return fail(res, 'Ya hay una cuenta con ese correo. Entra con tu correo y contraseña.');
      }
      const { rows } = await pool.query(
        `INSERT INTO usuarios (email, nombre, ape_paterno, ape_materno, num_cel, id_social, social, qr, email_verificado)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING id`,
        [correo, ...perfilSocial, sub, social, newQr(), ident.emailVerificado],
      );
      userId = rows[0].id;
    }
    await registerImei(userId, b.imei, idiomaDe(req.body));
    // Apple sólo manda el nombre la primera vez: se devuelve el perfil guardado para que la app lo muestre.
    const guardado = (await pool.query(
      'SELECT email, nombre, ape_paterno, ape_materno FROM usuarios WHERE id = $1', [userId])).rows[0];
    // La app debe usar este `idSocial` como usuario de Basic Auth.
    ok(res, {
      token: await newSession(userId), idSocial: sub,
      email: guardado.email.endsWith('@sin-correo.ciudadanovigilante') ? '' : guardado.email,
      nombre: guardado.nombre || '', apePaterno: guardado.ape_paterno || '', apeMaterno: guardado.ape_materno || '',
    });
  }));

  // --- Verificación de correo -------------------------------------------------
  const CODIGO_MINUTOS = 30;
  const MAX_INTENTOS = 5;

  /** Genera un código nuevo, guarda su hash y lo manda por correo. */
  async function enviarCodigo(user, { soloSiPasoUnMinuto = false, idioma = 'es' } = {}) {
    if (soloSiPasoUnMinuto) {
      const { rows } = await pool.query(
        "SELECT 1 FROM verificaciones_correo WHERE usuario_id = $1 AND enviado > now() - interval '1 minute'", [user.id]);
      if (rows.length) return false;
    }
    const codigo = String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
    await pool.query(
      `INSERT INTO verificaciones_correo (usuario_id, codigo_hash, expira, intentos, enviado)
       VALUES ($1, $2, now() + make_interval(mins => $3), 0, now())
       ON CONFLICT (usuario_id) DO UPDATE SET codigo_hash = EXCLUDED.codigo_hash, expira = EXCLUDED.expira,
         intentos = 0, enviado = now()`,
      [user.id, sha256(codigo), CODIGO_MINUTOS],
    );
    await mailer.send({ to: user.email, ...correoVerificacion({ nombre: user.nombre, codigo, idioma }) });
    return true;
  }

  r.post('/verificarCorreo', loginLimiter, publicAuth, wrap(async (req, res) => {
    const email = str(req.body.email);
    const codigo = str(req.body.codigo).replace(/\D/g, '');
    const { rows } = await pool.query(
      `SELECT u.*, v.codigo_hash, v.expira < now() AS vencido, v.intentos
       FROM usuarios u LEFT JOIN verificaciones_correo v ON v.usuario_id = u.id
       WHERE lower(u.email) = lower($1)`, [email]);
    const user = rows[0];
    if (!user || user.email_verificado || !user.codigo_hash) return fail(res, 'El código no es válido. Pide uno nuevo.');
    if (user.vencido) return fail(res, 'El código ya venció. Pide uno nuevo.');
    if (user.intentos >= MAX_INTENTOS) return fail(res, 'Demasiados intentos. Pide un código nuevo.');
    if (codigo.length !== 6 || !safeEqual(sha256(codigo), user.codigo_hash)) {
      await pool.query('UPDATE verificaciones_correo SET intentos = intentos + 1 WHERE usuario_id = $1', [user.id]);
      return fail(res, 'El código es incorrecto.');
    }
    await pool.query('UPDATE usuarios SET email_verificado = TRUE, actualizado = now() WHERE id = $1', [user.id]);
    await pool.query('DELETE FROM verificaciones_correo WHERE usuario_id = $1', [user.id]);
    await registerImei(user.id, req.body.imei, idiomaDe(req.body));
    ok(res, {
      token: await newSession(user.id),
      nombre: [user.nombre, user.ape_paterno, user.ape_materno].filter(Boolean).join(' '),
    });
  }));

  r.post('/reenviarCodigo', loginLimiter, publicAuth, wrap(async (req, res) => {
    if (!mailer.enabled) return fail(res, 'Por ahora no podemos enviar correos. Intenta más tarde.', 503);
    const { rows } = await pool.query(
      'SELECT id, email, nombre FROM usuarios WHERE lower(email) = lower($1) AND NOT email_verificado', [str(req.body.email)]);
    // Misma respuesta exista o no la cuenta, para no revelar qué correos están registrados.
    if (rows[0]) await enviarCodigo(rows[0], { soloSiPasoUnMinuto: true, idioma: idiomaDe(req.body) });
    ok(res);
  }));

  async function newSession(userId) {
    const token = newToken();
    await pool.query('INSERT INTO sesiones (token_hash, usuario_id) VALUES ($1, $2)', [sha256(token), userId]);
    return token;
  }

  async function registerImei(userId, imei, idioma, fcmToken) {
    const id = str(imei);
    if (!id) return;
    if (fcmToken === undefined) {
      await pool.query(
        `INSERT INTO dispositivos (imei, usuario_id, idioma) VALUES ($1, $2, $3)
         ON CONFLICT (imei) DO UPDATE SET usuario_id = EXCLUDED.usuario_id, idioma = EXCLUDED.idioma, actualizado = now()`,
        [id, userId, idioma],
      );
    } else {
      // Un token vacío no borra uno bueno: la app a veces lo manda antes de tenerlo.
      await pool.query(
        `INSERT INTO dispositivos (imei, usuario_id, fcm_token, idioma) VALUES ($1, $2, $3, $4)
         ON CONFLICT (imei) DO UPDATE SET usuario_id = EXCLUDED.usuario_id, idioma = EXCLUDED.idioma,
           fcm_token = CASE WHEN EXCLUDED.fcm_token = '' THEN dispositivos.fcm_token ELSE EXCLUDED.fcm_token END,
           actualizado = now()`,
        [id, userId, fcmToken, idioma],
      );
    }
  }

  r.post('/registroDispositivo', userAuth, wrap(async (req, res) => {
    const imei = str(req.body.imei);
    if (!imei) return fail(res, 'Falta el identificador del dispositivo');
    const token = str(req.body.tokenDispositivo);
    // Un mismo token FCM sólo puede pertenecer a un dispositivo.
    if (token) await pool.query('UPDATE dispositivos SET fcm_token = \'\' WHERE fcm_token = $1 AND imei <> $2', [token, imei]);
    await registerImei(req.user.id, imei, idiomaDe(req.body), token);
    ok(res);
  }));

  // --- Catálogo ---------------------------------------------------------------
  r.post('/estados', publicAuth, (_req, res) => ok(res, { estados: ESTADOS }));

  // --- Direcciones ------------------------------------------------------------
  const dirFields = (d = {}) => [
    str(d.identificador), str(d.telefono), str(d.referencia), str(d.calle), str(d.noExt), str(d.noInt),
    str(d.colonia), str(d.municipio), num(d.estadoId) || null, str(d.cp), str(d.pais), num(d.latitud), num(d.longitud),
  ];

  r.post('/agregarDireccion', userAuth, wrap(async (req, res) => {
    const d = req.body.direccion;
    if (!d || !str(d.identificador)) return fail(res, 'Ponle un nombre a la dirección');
    await pool.query(
      `INSERT INTO direcciones (usuario_id, identificador, telefono, referencia, calle, no_ext, no_int, colonia,
         municipio, estado_id, cp, pais, latitud, longitud)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14)`,
      [req.user.id, ...dirFields(d)],
    );
    ok(res);
  }));

  r.post('/actualizarDireccion', userAuth, wrap(async (req, res) => {
    const d = req.body.direccion || {};
    const id = num(d.direccionid);
    if (id === null) return fail(res, 'Falta la dirección');
    if (req.body.eliminar === true || req.body.eliminar === 'true') {
      const del = await pool.query('DELETE FROM direcciones WHERE id = $1 AND usuario_id = $2', [id, req.user.id]);
      return del.rowCount ? ok(res) : fail(res, 'La dirección no existe');
    }
    const upd = await pool.query(
      `UPDATE direcciones SET identificador=$3, telefono=$4, referencia=$5, calle=$6, no_ext=$7, no_int=$8, colonia=$9,
         municipio=$10, estado_id=$11, cp=$12, pais=$13, latitud=$14, longitud=$15
       WHERE id = $1 AND usuario_id = $2`,
      [id, req.user.id, ...dirFields(d)],
    );
    upd.rowCount ? ok(res) : fail(res, 'La dirección no existe');
  }));

  r.post('/obtenerDireccion', userAuth, wrap(async (req, res) => {
    const { rows } = await pool.query('SELECT * FROM direcciones WHERE usuario_id = $1 ORDER BY id', [req.user.id]);
    ok(res, {
      direccion: rows.map((d) => ({
        direccionid: d.id, identificador: d.identificador, telefono: d.telefono, referencia: d.referencia,
        calle: d.calle, noExt: d.no_ext, noInt: d.no_int, colonia: d.colonia, municipio: d.municipio,
        estadoId: d.estado_id, cp: d.cp, pais: d.pais, latitud: d.latitud, longitud: d.longitud,
      })),
    });
  }));

  // --- QR y red de miembros -------------------------------------------------------
  // Ojo: la app considera éxito `estatus == 0` en este servicio.
  r.post('/generarCodigo', userAuth, (req, res) => res.json({ estatus: 0, qr: req.user.qr }));

  r.post('/agregarMiembro', userAuth, wrap(async (req, res) => {
    const tipo = Number(req.body.tipo) === 2 ? 2 : 1;
    const { rows } = await pool.query('SELECT id FROM usuarios WHERE qr = $1', [str(req.body.qr)]);
    if (!rows.length) return fail(res, 'El código QR no es válido');
    const otro = rows[0].id;
    if (otro === req.user.id) return fail(res, 'No puedes agregarte a ti mismo');
    await pool.query(
      `INSERT INTO miembros (usuario_id, miembro_id, tipo) VALUES ($1,$2,$3), ($2,$1,$3)
       ON CONFLICT (usuario_id, miembro_id) DO UPDATE SET tipo = EXCLUDED.tipo`,
      [req.user.id, otro, tipo],
    );
    ok(res);
  }));

  r.post('/eliminarMiembro', userAuth, wrap(async (req, res) => {
    const otro = num(req.body.id);
    await pool.query(
      'DELETE FROM miembros WHERE (usuario_id = $1 AND miembro_id = $2) OR (usuario_id = $2 AND miembro_id = $1)',
      [req.user.id, otro],
    );
    ok(res);
  }));

  const listMembers = (tipo) => wrap(async (req, res) => {
    const { rows } = await pool.query(
      `SELECT u.id, trim(concat_ws(' ', u.nombre, u.ape_paterno, u.ape_materno)) AS nombre
       FROM miembros m JOIN usuarios u ON u.id = m.miembro_id
       WHERE m.usuario_id = $1 AND m.tipo = $2 ORDER BY nombre`,
      [req.user.id, tipo],
    );
    ok(res, { miembros: rows.map((m) => ({ id: m.id, nombre: m.nombre || traducir('Sin nombre', idiomaDe(req.body)) })) });
  });
  r.post('/miembrosFamiliares', userAuth, listMembers(1));
  r.post('/miembrosVecinos', userAuth, listMembers(2));

  // --- Alertas ------------------------------------------------------------------
  async function notifyNetwork(user, alerta) {
    const { rows } = await pool.query(
      `SELECT DISTINCT d.fcm_token, d.idioma FROM miembros m JOIN dispositivos d ON d.usuario_id = m.miembro_id
       WHERE m.usuario_id = $1 AND d.fcm_token <> ''`,
      [user.id],
    );
    const nombre = [user.nombre, user.ape_paterno].filter(Boolean).join(' ') || user.email;
    // Cada teléfono recibe el aviso en su idioma. Si falla un grupo, los demás se avisan igual.
    const enviar = async (idioma) => {
      const tokens = rows.filter((r) => r.idioma === idioma).map((r) => r.fcm_token);
      if (!tokens.length) return 0;
      const { title, body } = textoAlerta({ esSospechoso: alerta.tipo === 2, nombre, comentarios: alerta.comentarios }, idioma);
      try {
        return await enviarAlerta(tokens, {
          title, body,
          data: {
            tipo: alerta.tipo, alertaId: alerta.id, nombre, titulo: title, descripcion: body,
            comentario: alerta.comentarios, imagen: alerta.imagen,
            latitud: alerta.latitud_alerta ?? alerta.latitud, longitud: alerta.longitud_alerta ?? alerta.longitud,
          },
        }, async (malos) => {
          // Se borran para no seguir intentando; el teléfono manda uno nuevo al abrir la app.
          await pool.query("UPDATE dispositivos SET fcm_token = '' WHERE fcm_token = ANY($1)", [malos]);
        });
      } catch (e) {
        console.error('[push] Error al enviar la alerta', alerta.id, e.message);
        return 0;
      }
    };
    const [es, en] = await Promise.all([enviar('es'), enviar('en')]);
    return es + en;
  }

  async function createAlert(user, fields) {
    const { rows } = await pool.query(
      `INSERT INTO alertas (usuario_id, tipo, latitud, longitud, latitud_alerta, longitud_alerta, comentarios, imagen)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING *`,
      [user.id, fields.tipo, fields.latitud, fields.longitud, fields.latitudAlerta ?? null, fields.longitudAlerta ?? null,
        fields.comentarios ?? '', fields.imagen ?? null],
    );
    const alerta = rows[0];
    const notificados = await notifyNetwork(user, alerta);
    await pool.query('UPDATE alertas SET notificados = $1 WHERE id = $2', [notificados, alerta.id]);
    // `red`: cuántas personas tiene en su red (para que la app distinga "sin red" de "no se pudo avisar").
    const { rows: [r] } = await pool.query('SELECT count(*)::int AS n FROM miembros WHERE usuario_id = $1', [user.id]);
    return { notificados, red: r.n };
  }

  r.post('/botonPanico', userAuth, wrap(async (req, res) => {
    const lat = num(req.body.latitud), lng = num(req.body.longitud);
    // Sin ubicación (0,0) la alerta sale igual: es mejor avisar sin mapa que no avisar.
    const conUbicacion = lat !== null && lng !== null && (lat !== 0 || lng !== 0);
    ok(res, await createAlert(req.user, { tipo: 1, latitud: conUbicacion ? lat : null, longitud: conUbicacion ? lng : null }));
  }));

  r.post('/botonSospechoso', userAuth, wrap(async (req, res) => {
    let imagen = null;
    const foto = str(req.body.fotografia).replace(/^data:image\/\w+;base64,/, '');
    if (foto) {
      const buf = Buffer.from(foto, 'base64');
      if (buf.length < 100 || buf.length > 10 * 1024 * 1024) return fail(res, 'La fotografía no es válida');
      const name = crypto.randomUUID() + '.jpg';
      await fs.promises.writeFile(path.join(imagesDir, name), buf);
      imagen = `${config.publicUrl}${BASE}/imagen/${name}`;
    }
    const notificados = await createAlert(req.user, {
      tipo: 2, latitud: num(req.body.latitud), longitud: num(req.body.longitud),
      latitudAlerta: num(req.body.latitudAlerta), longitudAlerta: num(req.body.longitudAlerta),
      comentarios: str(req.body.comentarios).slice(0, 1000), imagen,
    });
    ok(res, notificados);
  }));

  // --- Borrar cuenta (App Store 5.1.1(v)) ---------------------------------------
  // Borra al usuario y, en cascada, sus sesiones, dispositivos, direcciones, red y alertas; luego las fotos.
  // Si la cuenta es de Apple, primero revoca el acceso con un `authorizationCode` recién pedido por la app.
  r.post('/eliminarCuenta', userAuth, wrap(async (req, res) => {
    const user = req.user;
    if (user.social === 'apple' && appleRevoker.enabled) {
      const code = str(req.body.authorizationCode);
      if (!code) return res.status(409).json({ estatus: 0, reautenticarApple: true, error: traducir('Confirma con Apple para borrar tu cuenta.', idiomaDe(req.body)) });
      try {
        await appleRevoker.revocar(code);
      } catch (e) {
        // No se bloquea el borrado: la persona aún puede quitar la app en Ajustes › Apple ID.
        console.error('[apple] No se pudo revocar el acceso:', e.message);
      }
    }
    const { rows } = await pool.query(
      'DELETE FROM alertas WHERE usuario_id = $1 AND imagen IS NOT NULL RETURNING imagen', [user.id]);
    await pool.query('DELETE FROM usuarios WHERE id = $1', [user.id]);
    for (const { imagen } of rows) {
      const name = path.basename(String(imagen));
      if (/^[0-9a-f-]{36}\.jpg$/.test(name)) await fs.promises.rm(path.join(imagesDir, name), { force: true });
    }
    console.log(`[cuenta] Usuario ${user.id} borrado (${user.social || 'correo'}, ${rows.length} fotos)`);
    ok(res);
  }));

  // La app descarga la foto con GET y las mismas credenciales.
  r.get('/imagen/:name', userAuth, (req, res) => {
    const name = req.params.name;
    if (!/^[0-9a-f-]{36}\.jpg$/.test(name)) return res.sendStatus(404);
    res.sendFile(path.join(imagesDir, name), { headers: { 'Cache-Control': 'private, max-age=86400' } },
      (err) => err && !res.headersSent && res.sendStatus(404));
  });

  app.use(BASE, r);

  // Páginas públicas que piden Apple y Meta: aviso de privacidad e instrucciones para borrar la cuenta.
  const paginas = new URL('./paginas/', import.meta.url);
  for (const [ruta, archivo] of [['/privacidad', 'privacidad.html'], ['/eliminar-cuenta', 'eliminar-cuenta.html'], ['/soporte', 'soporte.html'],
    ['/privacy', 'privacy.html'], ['/delete-account', 'delete-account.html'], ['/support', 'support.html'], ['/estilo.css', 'estilo.css']]) {
    app.get(ruta, (_req, res) => res.sendFile(new URL(archivo, paginas).pathname, { headers: { 'Cache-Control': 'public, max-age=3600' } }));
  }

  app.use((req, res) => fail(res, 'Servicio no encontrado', 404));
  // eslint-disable-next-line no-unused-vars
  app.use((err, _req, res, _next) => {
    if (err.type === 'entity.too.large') return fail(res, 'La información enviada es demasiado grande', 413);
    if (err.type === 'entity.parse.failed') return fail(res, 'Petición inválida', 400);
    console.error(err);
    fail(res, 'Ocurrió un error en el servidor', 500);
  });
  return app;
}
