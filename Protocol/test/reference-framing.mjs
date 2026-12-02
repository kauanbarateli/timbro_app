// Decodificador de quadros de referência e montagem do fluxo a partir de um caso de fixtures/framing.json.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

export function codificar(corpo) {
  const cabecalho = Buffer.alloc(4);
  cabecalho.writeUInt32LE(corpo.length); // ordem nativa do Apple Silicon
  return Buffer.concat([cabecalho, corpo]);
}

export class Decodificador {
  constructor(limite) {
    this.limite = limite;
    this.pendente = Buffer.alloc(0);
    this.erro = null;
  }

  /** @returns {Buffer[]} corpos completos entregues por este pedaço */
  alimentar(pedaco) {
    const entregues = [];
    if (this.erro) return entregues;
    this.pendente = Buffer.concat([this.pendente, pedaco]);
    while (this.pendente.length >= 4) {
      const tamanho = this.pendente.readUInt32LE(0);
      if (tamanho > this.limite) {
        this.erro = 'frame_too_large'; // decide pelo cabeçalho, sem esperar nem guardar o corpo
        return entregues;
      }
      if (this.pendente.length < 4 + tamanho) break;
      entregues.push(this.pendente.subarray(4, 4 + tamanho));
      this.pendente = this.pendente.subarray(4 + tamanho);
    }
    return entregues;
  }

  fim() {
    if (!this.erro && this.pendente.length > 0) this.erro = 'truncated';
  }
}

export function montarCorpo(especificacao, pastaMensagens) {
  if (especificacao.fixture) {
    const objeto = JSON.parse(readFileSync(join(pastaMensagens, especificacao.fixture), 'utf8'));
    return Buffer.from(JSON.stringify(objeto), 'utf8');
  }
  if (especificacao.raw !== undefined) return Buffer.from(especificacao.raw, 'utf8');
  const { totalBytes } = especificacao.padded;
  const moldura = Buffer.byteLength('{"v":1,"type":"ping","pad":""}');
  return Buffer.from(`{"v":1,"type":"ping","pad":"${'x'.repeat(totalBytes - moldura)}"}`, 'utf8');
}

export function montarFluxo(caso, pastaMensagens) {
  if (caso.declaredLength !== undefined) {
    const cabecalho = Buffer.alloc(4);
    cabecalho.writeUInt32LE(caso.declaredLength);
    return cabecalho;
  }
  const fluxo = Buffer.concat(caso.payloads.map((p) => codificar(montarCorpo(p, pastaMensagens))));
  return caso.truncateAfterBytes !== undefined ? fluxo.subarray(0, caso.truncateAfterBytes) : fluxo;
}

export function pedacos(fluxo, chunking) {
  if (chunking === 'all-at-once') return [fluxo];
  const tamanhos = chunking === 'byte-by-byte' ? [1] : chunking;
  const saida = [];
  let posicao = 0;
  for (let i = 0; posicao < fluxo.length; i++) {
    const t = tamanhos[Math.min(i, tamanhos.length - 1)];
    saida.push(fluxo.subarray(posicao, posicao + t));
    posicao += t;
  }
  return saida;
}
