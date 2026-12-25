import { handleCallback } from '@vercel/queue';
import { Schedules } from '@vercel/schedules';
import { aindaVale, leAvisos } from './_avisos.js';
import { enfileira, envia } from './_envio.js';

/** Recebe a ronda de 15 em 15 min e os avisos na hora certa. */
export const POST = handleCallback(
  async (m) => {
    const ronda = m.scheduleId != null;
    const codigo = ronda ? m.payload.codigo : m.codigo;
    const d = await leAvisos(codigo);
    if (ronda) {
      if (!d?.aparelhos.length) await Schedules.delete({ namespace: 'avisos', name: codigo });
      else await enfileira(codigo, d.lista);
      return;
    }
    const a = d && aindaVale(d.lista, m.i, m.q);
    if (!a || !d.aparelhos.length) return;
    if (!(await envia(d.aparelhos, { titulo: a.t, corpo: a.c, id: a.i }))) throw new Error('nenhum aparelho recebeu');
  },
  { retry: (_, meta) => (meta.deliveryCount > 3 ? { acknowledge: true } : { afterSeconds: 30 }) },
);
