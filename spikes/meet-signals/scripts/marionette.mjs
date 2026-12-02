// Cliente mínimo de Marionette (protocolo do geckodriver): dirige um Firefox aberto com -marionette.
// Só para o B1 automático e para depuração. Sem dependências.
import net from 'node:net';

export class Marionette {
  constructor(porta = 2828) {
    this.porta = porta;
    this.proximoId = 1;
    this.pendentes = new Map();
    this.sobra = '';
  }

  async conectar(tentativas = 120) {
    for (let i = 0; i < tentativas; i++) {
      try {
        await this.#abrir();
        return;
      } catch {
        await new Promise((r) => setTimeout(r, 500));
      }
    }
    throw new Error(`Marionette não respondeu na porta ${this.porta}`);
  }

  #abrir() {
    return new Promise((resolver, rejeitar) => {
      const socket = net.connect(this.porta, '127.0.0.1');
      let recebeuOla = false;
      socket.setEncoding('utf8');
      socket.once('error', rejeitar);
      socket.on('data', (texto) => {
        this.sobra += texto;
        for (;;) {
          const dois = this.sobra.indexOf(':');
          if (dois < 0) return;
          const tamanho = Number(this.sobra.slice(0, dois));
          if (Buffer.byteLength(this.sobra.slice(dois + 1)) < tamanho) return;
          const bytes = Buffer.from(this.sobra.slice(dois + 1));
          const corpo = bytes.subarray(0, tamanho).toString('utf8');
          this.sobra = bytes.subarray(tamanho).toString('utf8');
          const mensagem = JSON.parse(corpo);
          if (!recebeuOla) {
            recebeuOla = true;
            this.socket = socket;
            resolver();
          } else {
            const [, id, erro, resultado] = mensagem;
            const espera = this.pendentes.get(id);
            this.pendentes.delete(id);
            if (erro) espera?.rejeitar(new Error(`${erro.error}: ${erro.message}`));
            else espera?.resolver(resultado);
          }
        }
      });
    });
  }

  enviar(comando, parametros = {}) {
    const id = this.proximoId++;
    const corpo = JSON.stringify([0, id, comando, parametros]);
    return new Promise((resolver, rejeitar) => {
      this.pendentes.set(id, { resolver, rejeitar });
      this.socket.write(`${Buffer.byteLength(corpo)}:${corpo}`);
    });
  }

  async executar(script, args = []) {
    const { value } = await this.enviar('WebDriver:ExecuteScript', { script, args, sandbox: 'default', newSandbox: true });
    return value;
  }

  fechar() {
    this.socket?.destroy();
  }
}
