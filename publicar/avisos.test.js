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
test('o servidor carrega e envia com a biblioteca real', async () => {
  const webpush = await import('web-push');
  const { createECDH, randomBytes } = await import('node:crypto');
  const { publicKey, privateKey } = webpush.generateVAPIDKeys();
  Object.assign(process.env, { VAPID_ASSUNTO: 'https://exemplo.com', VAPID_PUBLICA: publicKey, VAPID_PRIVADA: privateKey });
  const { envia } = await import('./api/_envio.js');
  assert.equal(typeof (await import('./api/avisos.js')).POST, 'function');
  assert.equal(typeof (await import('./api/disparo.js')).POST, 'function');
  const dh = createECDH('prime256v1'); dh.generateKeys();
  const keys = { p256dh: dh.getPublicKey('base64url'), auth: randomBytes(16).toString('base64url') };
  // Porta fechada: chega até a rede (criptografia e chaves certas) e conta zero entregas.
  assert.equal(await envia([{ endpoint: 'https://127.0.0.1:9/x', keys }], { titulo: 'a' }), 0);
  webpush.setVapidDetails('https://exemplo.com', publicKey, privateKey);
  const d = await webpush.generateRequestDetails({ endpoint: 'https://127.0.0.1:9/x', keys }, 'oi');
  assert.ok(d.body.length > 0);
});
