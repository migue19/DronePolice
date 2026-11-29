// Verificación de inicio de sesión con Google y Facebook.
// La app manda el token de identidad (JWT) que le dio el proveedor; aquí se valida la firma con las llaves
// públicas del proveedor, el emisor, la audiencia (nuestra app) y la vigencia. Sólo entonces se confía en
// el id y el correo. Antes el backend creía lo que mandaba la app, y cualquiera podía entrar a una cuenta
// ajena con sólo conocer su correo.
import crypto from 'node:crypto';

const PROVEEDORES = {
  google: {
    jwks: 'https://www.googleapis.com/oauth2/v3/certs',
    emisores: ['accounts.google.com', 'https://accounts.google.com'],
  },
  facebook: {
    // Limited Login (OIDC): el SDK de iOS entrega un JWT firmado por Facebook.
    jwks: 'https://limited.facebook.com/.well-known/oauth/openid/jwks/',
    emisores: ['https://www.facebook.com', 'https://limited.facebook.com'],
  },
  apple: {
    // Sign in with Apple: identityToken de ASAuthorizationAppleIDCredential (audiencia = bundle ID).
    jwks: 'https://appleid.apple.com/auth/keys',
    emisores: ['https://appleid.apple.com'],
  },
};

export class TokenInvalido extends Error {}

const b64json = (s) => JSON.parse(Buffer.from(s, 'base64url').toString('utf8'));

async function fetchJwksPorRed(url) {
  const res = await fetch(url, { signal: AbortSignal.timeout(8000) });
  if (!res.ok) throw new Error(`JWKS ${url}: HTTP ${res.status}`);
  return res.json();
}

/**
 * @param {object} opts
 * @param {string[]} opts.googleClientIds  Client IDs de OAuth de la app iOS (audiencia válida del token de Google).
 * @param {string[]} opts.facebookAppIds   App ID(s) de Meta (audiencia del token de Facebook).
 * @param {string[]} [opts.appleBundleIds] Bundle ID(s) de la app iOS (audiencia del token de Apple).
 * @param {(url: string) => Promise<{keys: object[]}>} [opts.fetchJwks]  Inyectable para pruebas.
 */
export function createSocialVerifier({ googleClientIds, facebookAppIds, appleBundleIds = [], fetchJwks = fetchJwksPorRed }) {
  const cache = new Map(); // url -> { keys, hasta }
  const audiencias = { google: googleClientIds, facebook: facebookAppIds, apple: appleBundleIds };

  async function llave(url, kid) {
    let entrada = cache.get(url);
    // Si la llave no está (rotaron) se vuelve a pedir, como máximo una vez por minuto.
    if (!entrada || entrada.hasta < Date.now() || (!entrada.keys.some((k) => k.kid === kid) && entrada.pedido < Date.now() - 60_000)) {
      const { keys = [] } = await fetchJwks(url);
      entrada = { keys, hasta: Date.now() + 3_600_000, pedido: Date.now() };
      cache.set(url, entrada);
    }
    const jwk = entrada.keys.find((k) => k.kid === kid);
    if (!jwk) throw new TokenInvalido('Llave desconocida');
    return crypto.createPublicKey({ key: jwk, format: 'jwk' });
  }

  /**
   * Devuelve { sub, email, emailVerificado, nombre, apellido } o lanza TokenInvalido.
   * `nonce` (Apple): el valor original; el token debe traer su sha256, para que no se pueda reutilizar.
   */
  return async function verificar(red, token, { nonce } = {}) {
    const p = PROVEEDORES[red];
    const aud = audiencias[red] || [];
    if (!p || !aud.length) throw new TokenInvalido('Red social no soportada');
    const partes = String(token || '').split('.');
    if (partes.length !== 3) throw new TokenInvalido('Token mal formado');

    let header, payload;
    try {
      header = b64json(partes[0]);
      payload = b64json(partes[1]);
    } catch {
      throw new TokenInvalido('Token mal formado');
    }
    if (header.alg !== 'RS256' || !header.kid) throw new TokenInvalido('Algoritmo no permitido');

    const firmaOk = crypto.verify(
      'RSA-SHA256', Buffer.from(`${partes[0]}.${partes[1]}`), await llave(p.jwks, header.kid),
      Buffer.from(partes[2], 'base64url'),
    );
    if (!firmaOk) throw new TokenInvalido('Firma inválida');

    const ahora = Math.floor(Date.now() / 1000);
    const audToken = Array.isArray(payload.aud) ? payload.aud : [payload.aud];
    if (!p.emisores.includes(payload.iss)) throw new TokenInvalido('Emisor inválido');
    if (!audToken.some((a) => aud.includes(a))) throw new TokenInvalido('El token no es para esta app');
    if (typeof payload.exp !== 'number' || payload.exp < ahora - 60) throw new TokenInvalido('Token vencido');
    if (typeof payload.iat === 'number' && payload.iat > ahora + 300) throw new TokenInvalido('Token del futuro');
    if (!payload.sub) throw new TokenInvalido('Token sin usuario');
    if (red === 'apple') {
      const esperado = crypto.createHash('sha256').update(String(nonce || '')).digest('hex');
      if (!nonce || payload.nonce !== esperado) throw new TokenInvalido('Nonce inválido');
    }

    const email = typeof payload.email === 'string' ? payload.email.trim() : '';
    return {
      sub: String(payload.sub),
      email,
      // Google y Apple lo indican en el token; Facebook sólo entrega correos ya confirmados.
      emailVerificado: Boolean(email) && (red === 'facebook' || payload.email_verified === true || payload.email_verified === 'true'),
      nombre: payload.given_name || '',
      apellido: payload.family_name || '',
    };
  };
}
