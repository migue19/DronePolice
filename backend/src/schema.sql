-- Esquema idempotente: se aplica en cada arranque.

CREATE TABLE IF NOT EXISTS usuarios (
    id              SERIAL PRIMARY KEY,
    email           TEXT NOT NULL,
    -- bcrypt del MD5 que manda la app; NULL para cuentas sólo de redes sociales.
    password_hash   TEXT,
    nombre          TEXT NOT NULL DEFAULT '',
    ape_paterno     TEXT NOT NULL DEFAULT '',
    ape_materno     TEXT NOT NULL DEFAULT '',
    num_cel         TEXT NOT NULL DEFAULT '',
    id_social       TEXT NOT NULL,
    social          TEXT NOT NULL DEFAULT '',
    qr              TEXT NOT NULL UNIQUE,
    ultima_latitud  DOUBLE PRECISION,
    ultima_longitud DOUBLE PRECISION,
    creado          TIMESTAMPTZ NOT NULL DEFAULT now(),
    actualizado     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS usuarios_email_uq ON usuarios (lower(email));
-- Correo confirmado con código. Las cuentas que ya existían quedan como confirmadas;
-- las nuevas de correo y contraseña empiezan sin confirmar (las de Google/Facebook ya vienen verificadas).
ALTER TABLE usuarios ADD COLUMN IF NOT EXISTS email_verificado BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE usuarios ALTER COLUMN email_verificado SET DEFAULT FALSE;

-- Código vigente de verificación de correo (uno por usuario). Se guarda sólo su sha256.
CREATE TABLE IF NOT EXISTS verificaciones_correo (
    usuario_id  INTEGER PRIMARY KEY REFERENCES usuarios(id) ON DELETE CASCADE,
    codigo_hash TEXT NOT NULL,
    expira      TIMESTAMPTZ NOT NULL,
    intentos    INTEGER NOT NULL DEFAULT 0,
    enviado     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS usuarios_id_social_idx ON usuarios (id_social);

-- Una fila por inicio de sesión (el usuario puede estar en varios teléfonos).
-- token_hash = sha256 del token que la app manda como contraseña de Basic Auth.
CREATE TABLE IF NOT EXISTS sesiones (
    token_hash TEXT PRIMARY KEY,
    usuario_id INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    creado     TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS sesiones_usuario_idx ON sesiones (usuario_id);

CREATE TABLE IF NOT EXISTS dispositivos (
    imei        TEXT PRIMARY KEY,
    usuario_id  INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    fcm_token   TEXT NOT NULL DEFAULT '',
    actualizado TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Idioma de la app en ese teléfono ('es' o 'en'), para mandarle las notificaciones.
ALTER TABLE dispositivos ADD COLUMN IF NOT EXISTS idioma TEXT NOT NULL DEFAULT 'es';
CREATE INDEX IF NOT EXISTS dispositivos_usuario_idx ON dispositivos (usuario_id);

CREATE TABLE IF NOT EXISTS direcciones (
    id            SERIAL PRIMARY KEY,
    usuario_id    INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    identificador TEXT NOT NULL DEFAULT '',
    telefono      TEXT NOT NULL DEFAULT '',
    referencia    TEXT NOT NULL DEFAULT '',
    calle         TEXT NOT NULL DEFAULT '',
    no_ext        TEXT NOT NULL DEFAULT '',
    no_int        TEXT NOT NULL DEFAULT '',
    colonia       TEXT NOT NULL DEFAULT '',
    municipio     TEXT NOT NULL DEFAULT '',
    estado_id     INTEGER,
    cp            TEXT NOT NULL DEFAULT '',
    pais          TEXT NOT NULL DEFAULT '',
    latitud       DOUBLE PRECISION,
    longitud      DOUBLE PRECISION,
    creado        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS direcciones_usuario_idx ON direcciones (usuario_id);

-- tipo 1 = familiar, 2 = vecino. Se guarda en ambos sentidos.
CREATE TABLE IF NOT EXISTS miembros (
    usuario_id INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    miembro_id INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    tipo       SMALLINT NOT NULL CHECK (tipo IN (1, 2)),
    creado     TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (usuario_id, miembro_id)
);

-- tipo 1 = pánico, 2 = sospechoso.
CREATE TABLE IF NOT EXISTS alertas (
    id              SERIAL PRIMARY KEY,
    usuario_id      INTEGER NOT NULL REFERENCES usuarios(id) ON DELETE CASCADE,
    tipo            SMALLINT NOT NULL,
    latitud         DOUBLE PRECISION,
    longitud        DOUBLE PRECISION,
    latitud_alerta  DOUBLE PRECISION,
    longitud_alerta DOUBLE PRECISION,
    comentarios     TEXT NOT NULL DEFAULT '',
    imagen          TEXT,
    notificados     INTEGER NOT NULL DEFAULT 0,
    creado          TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS alertas_usuario_idx ON alertas (usuario_id, creado DESC);
