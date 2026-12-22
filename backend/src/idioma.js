// Idioma de cada petición y traducción de los mensajes al inglés.
// La app (5.1 o posterior) manda `idioma` en el cuerpo; las versiones anteriores no, y sólo están en español.

export const idiomaDe = (body) => (body?.idioma === 'en' ? 'en' : 'es');

/** Mensajes de error en inglés. La clave es el texto en español que se pasa a `fail`. */
export const EN = {
  'Credenciales inválidas': 'Invalid credentials',
  'Tu sesión no es válida, vuelve a iniciar sesión': 'Your session is no longer valid. Please sign in again.',
  'Demasiados intentos, espera unos minutos': 'Too many attempts. Please wait a few minutes.',
  'Usuario o contraseña incorrectos': 'Incorrect email or password',
  'Confirma tu correo: escribe el código que te enviamos.': 'Confirm your email: enter the code we sent you.',
  'El correo es obligatorio': 'Email is required',
  'La contraseña debe tener al menos 6 caracteres': 'The password must be at least 6 characters long',
  'Revisa el correo electrónico': 'Check the email address',
  'Por ahora no podemos enviar correos de verificación. Intenta más tarde.': 'We can’t send verification emails right now. Try again later.',
  'El correo ya está registrado': 'That email is already registered',
  'Faltan datos de la red social': 'Missing sign-in provider details',
  'No pudimos confirmar tu cuenta. Actualiza la app e intenta de nuevo.': 'We couldn’t confirm your account. Update the app and try again.',
  'Ya hay una cuenta con ese correo. Entra con tu correo y contraseña.': 'There’s already an account with that email. Sign in with your email and password.',
  'El código no es válido. Pide uno nuevo.': 'The code isn’t valid. Request a new one.',
  'El código ya venció. Pide uno nuevo.': 'The code has expired. Request a new one.',
  'Demasiados intentos. Pide un código nuevo.': 'Too many attempts. Request a new code.',
  'El código es incorrecto.': 'The code is incorrect.',
  'Por ahora no podemos enviar correos. Intenta más tarde.': 'We can’t send emails right now. Try again later.',
  'Falta el identificador del dispositivo': 'Missing device identifier',
  'Ponle un nombre a la dirección': 'Give the address a name',
  'Falta la dirección': 'Missing address',
  'La dirección no existe': 'That address doesn’t exist',
  'El código QR no es válido': 'The QR code isn’t valid',
  'No puedes agregarte a ti mismo': 'You can’t add yourself',
  'La fotografía no es válida': 'The photo isn’t valid',
  'Confirma con Apple para borrar tu cuenta.': 'Confirm with Apple to delete your account.',
  'Servicio no encontrado': 'Service not found',
  'La información enviada es demasiado grande': 'The information sent is too large',
  'Petición inválida': 'Invalid request',
  'Ocurrió un error en el servidor': 'Something went wrong on the server',
  'Sin nombre': 'No name',
};

export const traducir = (texto, idioma) => (idioma === 'en' ? EN[texto] ?? texto : texto);

/** Título y texto de la notificación de una alerta. */
export function textoAlerta({ esSospechoso, nombre, comentarios }, idioma) {
  const extra = comentarios ? `: ${comentarios}` : '';
  if (idioma === 'en') {
    return esSospechoso
      ? { title: 'Suspicious activity', body: `${nombre} reported suspicious activity${extra}` }
      : { title: 'Panic button!', body: `${nombre} needs help` };
  }
  return esSospechoso
    ? { title: 'Alerta de sospechoso', body: `${nombre} reportó a un sospechoso${extra}` }
    : { title: '¡Botón de pánico!', body: `${nombre} necesita ayuda` };
}
