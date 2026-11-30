// Revocar el acceso de Sign in with Apple al borrar una cuenta (App Store Review Guideline 5.1.1(v)).
// La app pide a Apple un `authorizationCode` nuevo justo antes de borrar; aquí se cambia por un
// refresh token y se revoca. Necesita una llave de Sign in with Apple (.p8) de la cuenta de desarrollador.
import crypto from 'node:crypto';

const APPLE = 'https://appleid.apple.com';

/**
 * @param {object} opts
 * @param {string} opts.teamId     Team ID de la cuenta de desarrollador.
 * @param {string} opts.keyId      Key ID de la llave de Sign in with Apple.
 * @param {string} opts.privateKey Contenido del .p8 (PEM). Sin llave, `enabled` es false.
 * @param {string} opts.clientId   Bundle ID de la app.
 * @param {typeof fetch} [opts.fetch]  Inyectable para pruebas.
 */
export function createAppleRevoker({ teamId, keyId, privateKey, clientId, fetch: f = fetch }) {
  const enabled = Boolean(teamId && keyId && privateKey && clientId);

  // client_secret: JWT ES256 firmado con la llave, válido unos minutos.
  function clientSecret() {
    const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
    const ahora = Math.floor(Date.now() / 1000);
    const datos = `${b64({ alg: 'ES256', kid: keyId })}.${b64({ iss: teamId, iat: ahora, exp: ahora + 300, aud: APPLE, sub: clientId })}`;
    const firma = crypto.sign('SHA256', Buffer.from(datos), { key: privateKey, dsaEncoding: 'ieee-p1363' });
    return `${datos}.${firma.toString('base64url')}`;
  }

  async function post(ruta, campos) {
    const res = await f(`${APPLE}${ruta}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ client_id: clientId, client_secret: clientSecret(), ...campos }),
      signal: AbortSignal.timeout(10_000),
    });
    const texto = await res.text();
    if (!res.ok) throw new Error(`Apple ${ruta}: HTTP ${res.status} ${texto.slice(0, 200)}`);
    return texto ? JSON.parse(texto) : {};
  }

  return {
    enabled,
    /** Cambia el código por tokens y revoca el refresh token. Lanza si Apple responde con error. */
    async revocar(authorizationCode) {
      const tokens = await post('/auth/token', { code: authorizationCode, grant_type: 'authorization_code' });
      const token = tokens.refresh_token || tokens.access_token;
      if (!token) throw new Error('Apple no devolvió token para revocar');
      await post('/auth/revoke', { token, token_type_hint: tokens.refresh_token ? 'refresh_token' : 'access_token' });
    },
  };
}
