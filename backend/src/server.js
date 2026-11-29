import fs from 'node:fs';
import pg from 'pg';
import { createApp } from './app.js';
import { initPush } from './push.js';
import { createMailer } from './mail.js';

const env = (k, d) => process.env[k] ?? d;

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
  const server = createApp({ pool, config, mailer: createMailer() }).listen(port, () => console.log(`[api] Escuchando en :${port}`));
  const stop = () => server.close(() => pool.end().then(() => process.exit(0)));
  process.on('SIGTERM', stop);
  process.on('SIGINT', stop);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
