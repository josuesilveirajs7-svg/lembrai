import { Schedules, SchedulesApiError } from '@vercel/schedules';
import { codigoValido, leAvisos } from './_avisos.js';
import { enfileira, envia } from './_envio.js';

/** O app chama ao ligar os avisos e quando a lista muda. */
export async function POST(request) {
  const { codigo, teste } = await request.json().catch(() => ({}));
  if (!codigoValido(codigo)) return Response.json({ erro: 'codigo' }, { status: 400 });
  const d = await leAvisos(codigo);
  if (!d) return Response.json({ erro: 'nao-encontrado' }, { status: 404 });
  if (teste) {
    const enviados = await envia(d.aparelhos, {
      titulo: 'Avisos ligados', corpo: 'O Lembraí vai avisar você por aqui.', id: 'teste',
    });
    return Response.json({ enviados }, { status: enviados ? 200 : 502 });
  }
  try {
    await Schedules.create({
      namespace: 'avisos',
      name: codigo,
      target: { topic: 'avisos' },
      expression: { type: 'cron', cron: '*/15 * * * *' },
      payload: { codigo },
    });
  } catch (e) {
    if (!(e instanceof SchedulesApiError && e.code === 'schedule_already_exists')) throw e;
  }
  return Response.json({ proximos: await enfileira(codigo, d.lista) });
}
