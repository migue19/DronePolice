// Correo transaccional por SMTP (Hostinger Mail, igual que Medora). Si faltan variables, el envío queda apagado
// y los endpoints que dependen de él responden que el servicio de correo no está disponible.
import nodemailer from 'nodemailer';

export function createMailer(env = process.env) {
  const { SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASSWORD, SMTP_FROM } = env;
  if (!SMTP_HOST || !SMTP_USER || !SMTP_PASSWORD || !SMTP_FROM) {
    console.warn('[mail] Sin SMTP configurado: no se enviarán correos de verificación.');
    return { enabled: false, send: async () => { throw new Error('SMTP no configurado'); } };
  }
  const port = Number(SMTP_PORT || 465);
  const transport = nodemailer.createTransport({
    host: SMTP_HOST, port, secure: port === 465,
    auth: { user: SMTP_USER, pass: SMTP_PASSWORD },
  });
  console.log(`[mail] SMTP listo (${SMTP_HOST}:${port}).`);
  return { enabled: true, send: (msg) => transport.sendMail({ from: SMTP_FROM, ...msg }) };
}

const escape = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

/** Correo con el código de 6 dígitos. */
export function correoVerificacion({ nombre, codigo }) {
  const saludo = nombre ? `Hola, ${nombre}:` : 'Hola:';
  return {
    subject: `${codigo} es tu código de Ciudadano Vigilante`,
    text: `${saludo}\n\nTu código para confirmar tu correo en Ciudadano Vigilante es: ${codigo}\n\n` +
      'Escríbelo en la app. Vence en 30 minutos.\n\nSi no creaste una cuenta, ignora este mensaje.',
    html: `<!doctype html><html lang="es"><body style="margin:0;background:#E8ECF2;font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#1C2B4A">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:32px 16px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#fff;border-radius:16px;overflow:hidden">
<tr><td style="background:#1C2B4A;padding:20px 24px;color:#fff;font-size:20px;font-weight:800">Ciudadano <span style="font-weight:500">Vigilante</span></td></tr>
<tr><td style="padding:28px 24px">
<p style="margin:0 0 12px;font-size:16px">${escape(saludo)}</p>
<p style="margin:0 0 20px;font-size:16px;line-height:1.5">Este es tu código para confirmar tu correo:</p>
<p style="margin:0 0 20px;font-size:36px;font-weight:800;letter-spacing:8px;text-align:center">${escape(codigo)}</p>
<p style="margin:0 0 8px;font-size:14px;color:#5B6578">Escríbelo en la app. Vence en 30 minutos.</p>
<p style="margin:0;font-size:14px;color:#5B6578">Si no creaste una cuenta, ignora este mensaje.</p>
</td></tr></table></td></tr></table></body></html>`,
  };
}
