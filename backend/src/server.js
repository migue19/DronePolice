import fs from 'node:fs';
import pg from 'pg';
import { createApp } from './app.js';
import { initPush } from './push.js';
import { createMailer } from './mail.js';
import { createSocialVerifier } from './social.js';
import { createAppleRevoker } from './apple.js';

const env = (k, d) => process.env[k] ?? d;
const lista = (v) => String(v).split(',').map((x) => x.trim()).filter(Boolean);

const pool = new pg.Pool({ connectionString: env('DATABASE_URL'), max: 10 });

const config = {
  publicUrl: env('PUBLIC_URL', 'http://localhost:3000').replace(/\/$/, ''),
  imagesDir: env('IMAGES_DIR', '/data/imagenes'),
  // Credencial de arranque que trae la app antes del login (no es secreta).
  bootstrapUser: env('BOOTSTRAP_USER', 'start@dronpolice.com'),
  bootstrapToken: env('BOOTSTRAP_TOKEN', 'tok_1234567890'),
};

async function main() {
  const schema = fs.readFileSync(new URL('./schema.sql', import.meta.url), 'utf8');
  for (let i = 1; ; i++) {
    try {
      await pool.query(schema);
      break;
    } catch (e) {
      if (i >= 30) throw e;
      console.log(`[db] Esperando a PostgreSQL (${e.code || e.message})...`);
      await new Promise((r) => setTimeout(r, 2000));
    }
  }
  initPush();
  const port = Number(env('PORT', 3000));
  const verificarSocial = createSocialVerifier({
    // Client IDs de OAuth de la app iOS.
    googleClientIds: lista(env('GOOGLE_CLIENT_IDS',
      '1003991580884-lpeclqbqe1e7kf22vfdmhdfrqqbk34nf.apps.googleusercontent.com,' + // proyecto ciudadano-vigilante-6f4e8
      '619319322542-8qn9ojar105ipnh49k211sp5u24v2d9e.apps.googleusercontent.com')), // proyecto anterior (apps ya instaladas)
    facebookAppIds: lista(env('FACEBOOK_APP_IDS', '1808759749453243')),
    appleBundleIds: lista(env('APPLE_BUNDLE_IDS', 'com.inovaweb.DronePolice')),
  });
  // Llave de Sign in with Apple para revocar el acceso al borrar una cuenta (la sube Miguel con subir-apple.sh).
  const llaveApple = env('APPLE_SIGNIN_KEY_FILE', '/run/secrets/apple-signin.p8');
  const appleRevoker = createAppleRevoker({
    teamId: env('APPLE_TEAM_ID', 'MC2W678MVZ'),
    keyId: env('APPLE_SIGNIN_KEY_ID', ''),
    privateKey: fs.existsSync(llaveApple) ? fs.readFileSync(llaveApple, 'utf8') : '',
    clientId: 'com.inovaweb.DronePolice',
  });
  console.log(`[apple] Revocación de Sign in with Apple ${appleRevoker.enabled ? 'activa' : 'desactivada (falta la llave)'}`);
  const server = createApp({ pool, config, mailer: createMailer(), verificarSocial, appleRevoker }).listen(port, () => console.log(`[api] Escuchando en :${port}`));
  const stop = () => server.close(() => pool.end().then(() => process.exit(0)));
  process.on('SIGTERM', stop);
  process.on('SIGINT', stop);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
