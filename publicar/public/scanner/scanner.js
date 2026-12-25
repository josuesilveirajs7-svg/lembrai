// Scanner de documentos. Roda no aparelho, fora da tela principal, com OpenCV.
let cv;
const pronto = (async () => {
  importScripts('opencv.js');
  cv = self.cv instanceof Promise ? await self.cv : self.cv;
  if (!cv.Mat) await new Promise((ok) => { cv.onRuntimeInitialized = ok; });
})();

const LADO_FONTE = 4096, LADO_SAIDA = 3508; // A4 a 300 dpi
let chaveAtual, fonte; // última foto aberta

/** Executa liberando a memória do OpenCV no fim. */
function comMats(f) {
  const l = [];
  try { return f((m) => (l.push(m), m)); } finally { l.forEach((m) => m.delete()); }
}

function tela(w, h) {
  const c = new OffscreenCanvas(w, h);
  return [c, c.getContext('2d', { willReadFrequently: true })];
}

async function abre(chave, bytes) {
  if (chave === chaveAtual) return;
  const b = await createImageBitmap(new Blob([bytes]), { imageOrientation: 'from-image' });
  const e = Math.min(1, LADO_FONTE / Math.max(b.width, b.height));
  const [c, x] = tela(Math.round(b.width * e), Math.round(b.height * e));
  x.imageSmoothingQuality = 'high';
  x.drawImage(b, 0, 0, c.width, c.height);
  b.close();
  fonte = c;
  chaveAtual = chave;
}

const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

/** Começa no canto superior esquerdo e segue no sentido do relógio. */
function ordena(p) {
  const cx = p.reduce((s, q) => s + q[0], 0) / 4, cy = p.reduce((s, q) => s + q[1], 0) / 4;
  const o = [...p].sort((a, b) => Math.atan2(a[1] - cy, a[0] - cx) - Math.atan2(b[1] - cy, b[0] - cx));
  let i = 0;
  o.forEach((q, k) => { if (q[0] + q[1] < o[i][0] + o[i][1]) i = k; });
  return [...o.slice(i), ...o.slice(0, i)];
}

function detecta() {
  const e = 600 / Math.max(fonte.width, fonte.height);
  const w = Math.round(fonte.width * e), h = Math.round(fonte.height * e);
  const [, x] = tela(w, h);
  x.imageSmoothingQuality = 'high';
  x.drawImage(fonte, 0, 0, w, h);
  const melhor = comMats((m) => {
    const rgba = m(cv.matFromImageData(x.getImageData(0, 0, w, h)));
    const rgb = m(new cv.Mat()), hsv = m(new cv.Mat()), cinza = m(new cv.Mat());
    cv.cvtColor(rgba, rgb, cv.COLOR_RGBA2RGB);
    cv.cvtColor(rgb, hsv, cv.COLOR_RGB2HSV);
    cv.cvtColor(rgba, cinza, cv.COLOR_RGBA2GRAY);
    const canais = m(new cv.MatVector());
    cv.split(hsv, canais);
    const sat = m(canais.get(1));
    const k3 = m(cv.Mat.ones(3, 3, cv.CV_8U)), k9 = m(cv.Mat.ones(9, 9, cv.CV_8U));

    const bordas = m(cv.Mat.zeros(h, w, cv.CV_8U));
    const mapas = [];
    for (const canal of [cinza, sat]) {
      // Fecha as letras para sobrar só o contorno da folha.
      const liso = m(new cv.Mat());
      cv.morphologyEx(canal, liso, canal === cinza ? cv.MORPH_CLOSE : cv.MORPH_OPEN, k9);
      cv.GaussianBlur(liso, liso, new cv.Size(5, 5), 0);
      for (const [a, b] of [[20, 60], [50, 140]]) {
        const c = m(new cv.Mat());
        cv.Canny(liso, c, a, b);
        cv.dilate(c, c, k3);
        cv.bitwise_or(bordas, c, bordas);
        mapas.push(c);
      }
      const o = m(new cv.Mat());
      cv.threshold(liso, o, 0, 255, (canal === cinza ? cv.THRESH_BINARY : cv.THRESH_BINARY_INV) + cv.THRESH_OTSU);
      mapas.push(o);
    }

    // Quanto de cada lado do quadrilátero cai mesmo em cima de uma borda.
    const apoio = (q) => {
      let menor = 1, soma = 0;
      for (let i = 0; i < 4; i++) {
        const a = q[i], b = q[(i + 1) % 4], n = Math.ceil(dist(a, b) / 3);
        let ok = 0;
        for (let t = 0; t <= n; t++) {
          const px = Math.round(a[0] + ((b[0] - a[0]) * t) / n), py = Math.round(a[1] + ((b[1] - a[1]) * t) / n);
          let v = 0;
          for (let dy = -1; dy <= 1 && !v; dy++) for (let dx = -1; dx <= 1 && !v; dx++) {
            const X = px + dx, Y = py + dy;
            if (X >= 0 && Y >= 0 && X < w && Y < h) v = bordas.data[Y * w + X];
          }
          if (v) ok++;
        }
        const r = ok / (n + 1);
        soma += r / 4; menor = Math.min(menor, r);
      }
      return (soma + menor) / 2;
    };

    let melhor = null;
    for (const mapa of mapas) {
      const cs = m(new cv.MatVector()), hi = m(new cv.Mat());
      cv.findContours(mapa, cs, hi, cv.RETR_LIST, cv.CHAIN_APPROX_SIMPLE);
      for (let i = 0; i < cs.size(); i++) {
        comMats((n) => {
          const c = n(cs.get(i));
          if (c.rows < 4) return;
          const casco = n(new cv.Mat());
          cv.convexHull(c, casco);
          const area = cv.contourArea(casco);
          if (area < 0.12 * w * h) return;
          const per = cv.arcLength(casco, true);
          for (const eps of [0.015, 0.03, 0.05, 0.08]) {
            const p = n(new cv.Mat());
            cv.approxPolyDP(casco, p, eps * per, true);
            if (p.rows < 4) return;
            if (p.rows !== 4) continue;
            const q = ordena([0, 1, 2, 3].map((j) => [p.data32S[j * 2], p.data32S[j * 2 + 1]]));
            let reto = 1;
            for (let j = 0; j < 4; j++) {
              const a = q[(j + 3) % 4], b = q[j], d = q[(j + 1) % 4];
              const cos = Math.abs(((a[0] - b[0]) * (d[0] - b[0]) + (a[1] - b[1]) * (d[1] - b[1])) / (dist(a, b) * dist(d, b) || 1));
              reto = Math.min(reto, 1 - cos);
            }
            if (reto < 0.4) return;
            // A moldura da própria foto não é a folha.
            const moldura = q.filter(([X, Y]) => (X < 4 || X > w - 5) && (Y < 4 || Y > h - 5)).length;
            if (moldura > 2) return;
            const nota = Math.pow(apoio(q), 2) * Math.sqrt(area / (w * h)) * (0.5 + reto / 2);
            if (!melhor || nota > melhor.nota) melhor = { nota, q };
            return;
          }
        });
      }
    }
    return melhor;
  });
  const achou = !!melhor && melhor.nota > 0.12;
  const q = achou ? melhor.q.map(([a, b]) => [a / w, b / h]) : [[0.04, 0.04], [0.96, 0.04], [0.96, 0.96], [0.04, 0.96]];
  return JSON.stringify({ w: fonte.width, h: fonte.height, achou, cantos: q });
}

const jpeg = async (c, q) => new Uint8Array(await (await c.convertToBlob({ type: 'image/jpeg', quality: q })).arrayBuffer());

async function previa() {
  const e = Math.min(1, 1400 / Math.max(fonte.width, fonte.height));
  const [c, x] = tela(Math.round(fonte.width * e), Math.round(fonte.height * e));
  x.imageSmoothingQuality = 'high';
  x.drawImage(fonte, 0, 0, c.width, c.height);
  return jpeg(c, 0.8);
}

/** Tira sombras e amarelado: divide a imagem pelo papel estimado. */
function clareia(m, img) {
  const w = img.cols, h = img.rows, e = 900 / Math.max(w, h);
  const papel = m(new cv.Mat());
  cv.resize(img, papel, new cv.Size(Math.max(8, Math.round(w * e)), Math.max(8, Math.round(h * e))), 0, 0, cv.INTER_AREA);
  // Fechamento: apaga as letras sem mexer na borda das sombras.
  const k = m(cv.getStructuringElement(cv.MORPH_ELLIPSE, new cv.Size(25, 25)));
  cv.morphologyEx(papel, papel, cv.MORPH_CLOSE, k);
  cv.medianBlur(papel, papel, 5);
  cv.GaussianBlur(papel, papel, new cv.Size(5, 5), 0);
  cv.resize(papel, papel, new cv.Size(w, h), 0, 0, cv.INTER_LINEAR);
  cv.divide(img, papel, img, 255);
}

function niveis(m, img, preto, branco, gama) {
  const t = m(new cv.Mat(1, 256, cv.CV_8U));
  for (let i = 0; i < 256; i++) {
    const v = Math.min(1, Math.max(0, (i - preto) / (branco - preto)));
    t.data[i] = Math.round(255 * Math.pow(v, gama));
  }
  cv.LUT(img, t, img);
}

async function trata({ cantos, filtro, giro }) {
  // Entra um fio para dentro, para não pegar o fundo na beirada.
  const cx = cantos.reduce((s, c) => s + c[0], 0) / 4, cy = cantos.reduce((s, c) => s + c[1], 0) / 4;
  const q = cantos.map(([a, b]) => [(a + (cx - a) * 0.016) * fonte.width, (b + (cy - b) * 0.016) * fonte.height]);
  let w = Math.max(dist(q[0], q[1]), dist(q[3], q[2])), h = Math.max(dist(q[0], q[3]), dist(q[1], q[2]));
  // Perto de A4 (ou ofício deitado), usa a proporção exata.
  const r = Math.max(w, h) / Math.min(w, h);
  if (Math.abs(r / Math.SQRT2 - 1) < 0.09) {
    if (h >= w) h = w * Math.SQRT2; else w = h * Math.SQRT2;
  }
  const e = Math.min(1, LADO_SAIDA / Math.max(w, h));
  w = Math.max(16, Math.round(w * e)); h = Math.max(16, Math.round(h * e));
  const saida = comMats((m) => {
    const dados = fonte.getContext('2d').getImageData(0, 0, fonte.width, fonte.height);
    const src = m(cv.matFromImageData(dados)), img = m(new cv.Mat());
    const de = m(cv.matFromArray(4, 1, cv.CV_32FC2, q.flat()));
    const para = m(cv.matFromArray(4, 1, cv.CV_32FC2, [0, 0, w, 0, w, h, 0, h]));
    const p = m(cv.getPerspectiveTransform(de, para));
    cv.warpPerspective(src, img, p, new cv.Size(w, h), cv.INTER_CUBIC, cv.BORDER_REPLICATE);
    cv.cvtColor(img, img, filtro === 'pb' ? cv.COLOR_RGBA2GRAY : cv.COLOR_RGBA2RGB);
    if (filtro !== 'original') {
      clareia(m, img);
      const liso = m(new cv.Mat());
      cv.GaussianBlur(img, liso, new cv.Size(0, 0), 1.6);
      cv.addWeighted(img, 1.6, liso, -0.6, 0, img);
      if (filtro === 'pb') niveis(m, img, 95, 205, 1.1); else niveis(m, img, 40, 228, 1.1);
    }
    if (giro) cv.rotate(img, img, [0, cv.ROTATE_90_CLOCKWISE, cv.ROTATE_180, cv.ROTATE_90_COUNTERCLOCKWISE][giro]);
    const fim = m(new cv.Mat());
    cv.cvtColor(img, fim, filtro === 'pb' ? cv.COLOR_GRAY2RGBA : cv.COLOR_RGB2RGBA);
    return new ImageData(new Uint8ClampedArray(fim.data), fim.cols, fim.rows);
  });
  const [c, x] = tela(saida.width, saida.height);
  x.putImageData(saida, 0, 0);
  return jpeg(c, 0.82);
}

// Um pedido por vez, na ordem.
let fila = Promise.resolve();
onmessage = ({ data: { id, op, chave, bytes, opcoes } }) => {
  fila = fila.then(async () => {
    try {
      await pronto;
      if (op === 'aquece') return postMessage({ id, r: '' });
      await abre(chave, bytes);
      const r = op === 'detecta' ? detecta() : op === 'previa' ? await previa() : await trata(JSON.parse(opcoes));
      postMessage({ id, r }, r.buffer ? [r.buffer] : []);
    } catch (e) {
      const texto = typeof e === 'number' && cv?.exceptionFromPtr ? cv.exceptionFromPtr(e).msg : String(e?.message ?? e);
      postMessage({ id, erro: texto });
    }
  });
};
