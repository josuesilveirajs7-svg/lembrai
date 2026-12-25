import { send } from '@vercel/queue';
import * as webpush from 'web-push';
import { naJanela } from './_avisos.js';

export async function envia(aparelhos, aviso) {
  webpush.setVapidDetails(process.env.VAPID_ASSUNTO, process.env.VAPID_PUBLICA, process.env.VAPID_PRIVADA);
  const r = await Promise.allSettled(
    aparelhos.map((a) =>
      webpush.sendNotification(a, JSON.stringify(aviso), { TTL: 3600, urgency: 'high' })),
  );
  for (const x of r) if (x.status === 'rejected') console.error('envio', x.reason?.statusCode, x.reason?.body);
  return r.filter((x) => x.status === 'fulfilled').length;
}

/** Põe na fila os avisos próximos. A chave impede repetir o mesmo aviso. */
export async function enfileira(codigo, lista) {
  const l = naJanela(lista, Date.now());
  await Promise.all(l.map(({ i, q, espera }) =>
    send('avisos', { codigo, i, q }, {
      ...(espera > 0 && { delaySeconds: espera }),
      idempotencyKey: `${codigo}:${i}:${q}`,
    })));
  return l.length;
}
