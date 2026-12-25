// Regras dos avisos, sem depender da Vercel (testadas em avisos.test.js).
const BANCO =
  'https://firestore.googleapis.com/v1/projects/lembrai-1ad8f/databases/(default)/documents/avisos/';
const MIN = 60_000;
// O agendador roda a cada 15 min, com até 15 de atraso.
export const JANELA = 40 * MIN;

export const codigoValido = (c) => typeof c === 'string' && /^[A-Za-z0-9-]{32,80}$/.test(c);

/** Lista de lembretes e aparelhos, ou null se não existir mais. */
export async function leAvisos(codigo) {
  const r = await fetch(BANCO + codigo);
  if (r.status === 404 || r.status === 403) return null;
  if (!r.ok) throw new Error(`Firestore ${r.status}`);
  const f = (await r.json()).fields ?? {};
  const aparelhos = Object.values(f.aparelhos?.mapValue?.fields ?? {}).flatMap((x) => {
    try { return [JSON.parse(x.stringValue)]; } catch { return []; }
  });
  return { lista: JSON.parse(f.dados?.stringValue || '[]'), aparelhos: aparelhos.filter(enderecoValido) };
}

const SERVICOS = ['fcm.googleapis.com', '.push.apple.com', '.push.services.mozilla.com', '.notify.windows.com'];
/** Só envia aos serviços de notificação dos navegadores. */
export function enderecoValido(a) {
  try {
    const u = new URL(a.endpoint);
    return u.protocol === 'https:' && !!a.keys?.auth && !!a.keys?.p256dh &&
      SERVICOS.some((s) => (s[0] === '.' ? u.hostname.endsWith(s) : u.hostname === s));
  } catch { return false; }
}

/** O que cai na janela atual, com a espera exata em segundos. */
export const naJanela = (lista, agora) =>
  lista
    .filter((a) => a.q > agora - 2 * MIN && a.q <= agora + JANELA)
    .map((a) => ({ i: a.i, q: a.q, espera: Math.max(0, Math.round((a.q - agora) / 1000)) }));

/** Confere na hora do envio: o compromisso pode ter mudado ou sido apagado. */
export const aindaVale = (lista, i, q) => lista.find((a) => a.i === i && a.q === q);
