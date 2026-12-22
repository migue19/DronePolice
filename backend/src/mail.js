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
export function correoVerificacion({ nombre, codigo, idioma = 'es' }) {
  const t = idioma === 'en' ? {
    saludo: nombre ? `Hi ${nombre},` : 'Hi,',
    asunto: `${codigo} is your Ciudadano Vigilante code`,
    intro: 'Your code to confirm your email in Ciudadano Vigilante is:',
    introHtml: 'This is your code to confirm your email:',
    vence: 'Enter it in the app. It expires in 30 minutes.',
    ignora: 'If you didn’t create an account, ignore this message.',
  } : {
    saludo: nombre ? `Hola, ${nombre}:` : 'Hola:',
    asunto: `${codigo} es tu código de Ciudadano Vigilante`,
    intro: 'Tu código para confirmar tu correo en Ciudadano Vigilante es:',
    introHtml: 'Este es tu código para confirmar tu correo:',
    vence: 'Escríbelo en la app. Vence en 30 minutos.',
    ignora: 'Si no creaste una cuenta, ignora este mensaje.',
  };
  return {
    subject: t.asunto,
    text: `${t.saludo}\n\n${t.intro} ${codigo}\n\n${t.vence}\n\n${t.ignora}`,
    html: `<!doctype html><html lang="${idioma}"><body style="margin:0;background:#E8ECF2;font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;color:#1C2B4A">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:32px 16px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#fff;border-radius:16px;overflow:hidden">
<tr><td style="background:#1C2B4A;padding:20px 24px;color:#fff;font-size:20px;font-weight:800">Ciudadano <span style="font-weight:500">Vigilante</span></td></tr>
<tr><td style="padding:28px 24px">
<p style="margin:0 0 12px;font-size:16px">${escape(t.saludo)}</p>
<p style="margin:0 0 20px;font-size:16px;line-height:1.5">${t.introHtml}</p>
<p style="margin:0 0 20px;font-size:36px;font-weight:800;letter-spacing:8px;text-align:center">${escape(codigo)}</p>
<p style="margin:0 0 8px;font-size:14px;color:#5B6578">${t.vence}</p>
<p style="margin:0;font-size:14px;color:#5B6578">${t.ignora}</p>
</td></tr></table></td></tr></table></body></html>`,
  };
}
