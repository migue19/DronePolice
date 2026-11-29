// Notificaciones por Firebase Cloud Messaging.
// Si no hay cuenta de servicio configurada, las alertas se guardan igual y se registra el aviso.
import fs from 'node:fs';
import admin from 'firebase-admin';

let messaging = null;

export function initPush() {
  const file = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (!file || !fs.existsSync(file)) {
    console.warn('[push] Sin cuenta de servicio de Firebase: las notificaciones están desactivadas.');
    return false;
  }
  admin.initializeApp({ credential: admin.credential.cert(JSON.parse(fs.readFileSync(file, 'utf8'))) });
  messaging = admin.messaging();
  console.log('[push] Firebase Cloud Messaging listo.');
  return true;
}

export const pushEnabled = () => messaging !== null;

// Errores que significan que el token ya no sirve (app desinstalada, token de otro proyecto de Firebase…).
const TOKEN_INSERVIBLE = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/mismatched-credential',
  'messaging/invalid-argument',
]);

/**
 * Envía la alerta a los tokens dados. Devuelve cuántos la recibieron.
 * `alInservible(tokens)` recibe los tokens que FCM rechazó para siempre, para borrarlos.
 */
export async function sendAlert(tokens, { title, body, data }, alInservible = async () => {}) {
  if (!messaging || tokens.length === 0) return 0;
  const stringData = Object.fromEntries(
    Object.entries(data).map(([k, v]) => [k, v == null ? '' : String(v)]),
  );
  let ok = 0;
  // FCM acepta hasta 500 tokens por envío.
  for (let i = 0; i < tokens.length; i += 500) {
    const res = await messaging.sendEachForMulticast({
      tokens: tokens.slice(i, i + 500),
      notification: { title, body },
      data: stringData,
      apns: { payload: { aps: { sound: 'default' } } },
    });
    ok += res.successCount;
    const malos = [];
    res.responses.forEach((r, j) => {
      if (r.success) return;
      const codigo = r.error?.code || 'desconocido';
      console.warn(`[push] Token rechazado (${codigo}): ${tokens[i + j].slice(0, 10)}…`);
      if (TOKEN_INSERVIBLE.has(codigo)) malos.push(tokens[i + j]);
    });
    if (malos.length) await alInservible(malos);
  }
  return ok;
}
