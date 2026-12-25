import test from 'node:test';
import assert from 'node:assert/strict';
import { aindaVale, codigoValido, enderecoValido, JANELA, naJanela } from './api/_avisos.js';

const M = 60_000, agora = 1_800_000_000_000;
test('só entra o que está na janela, com a espera exata', () => {
  const l = [-5, 0, 10, 40, 41].map((m) => ({ i: 'e' + m, q: agora + m * M }));
  assert.deepEqual(naJanela(l, agora).map((a) => [a.i, a.espera]), [['e0', 0], ['e10', 600], ['e40', 2400]]);
});
test('rondas com o maior atraso possível não deixam buraco', () => assert.ok(JANELA >= 30 * M));
test('compromisso mudado ou apagado não avisa', () => {
  const l = [{ i: 'a', q: 2, t: 'novo' }];
  assert.equal(aindaVale(l, 'a', 1), undefined);
  assert.equal(aindaVale(l, 'a', 2).t, 'novo');
});
test('recusa endereços e códigos estranhos', () => {
  const k = { auth: 'x', p256dh: 'y' };
  assert.ok(enderecoValido({ endpoint: 'https://fcm.googleapis.com/fcm/send/1', keys: k }));
  assert.ok(enderecoValido({ endpoint: 'https://web.push.apple.com/1', keys: k }));
  for (const endpoint of ['http://fcm.googleapis.com/', 'https://localhost/', 'https://xfcm.googleapis.com/', 'https://a.com/.push.apple.com'])
    assert.ok(!enderecoValido({ endpoint, keys: k }), endpoint);
  assert.ok(!codigoValido('../usuarios/x') && codigoValido('a'.repeat(36)));
});
