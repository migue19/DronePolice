import fs from 'node:fs';
import pg from 'pg';
import { createApp } from './app.js';
import { initPush } from './push.js';
import { createMailer } from './mail.js';
import { createSocialVerifier } from './social.js';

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
    // Client IDs de OAuth de la app iOS. Se acepta el del proyecto anterior mientras se migra al nuevo.
    googleClientIds: lista(env('GOOGLE_CLIENT_IDS', '619319322542-8qn9ojar105ipnh49k211sp5u24v2d9e.apps.googleusercontent.com')),
    facebookAppIds: lista(env('FACEBOOK_APP_IDS', '1808759749453243')),
  });
  const server = createApp({ pool, config, mailer: createMailer(), verificarSocial }).listen(port, () => console.log(`[api] Escuchando en :${port}`));
  const stop = () => server.close(() => pool.end().then(() => process.exit(0)));
  process.on('SIGTERM', stop);
  process.on('SIGINT', stop);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
