// @vitest-environment jsdom
import { afterEach, describe, expect, it } from 'vitest';
import { buildSample, Masker } from '../extension/src/anonymize';
import { grade, legendas, montar, pessoas, tile } from './fake-meet';

afterEach(() => {
  document.body.innerHTML = '';
  document.title = '';
});

const VAZAMENTOS = /maria|souza|jo[ãa]o|pereira|googleusercontent|spaces\/abc|devices\/[12]|@|https?:/iu;

function paginaComNomes() {
  document.title = 'Revisão com Maria Souza - Google Meet';
  montar(
    document,
    grade(
      tile('1', 'Maria Souza', '<img src="https://lh3.googleusercontent.com/a/ACg8oc=s96" alt="Foto de Maria Souza" srcset="https://x/y 2x">'),
      tile('2', 'João Pereira (apresentando)', '<a href="https://meet.google.com/abc-defg-hij?authuser=1">link</a>'),
      tile('3', 'Você', '<div data-self-name="Você"></div>'),
    ) +
      legendas({ nome: 'Maria Souza', texto: 'João, pode repetir? Escreve para maria@empresa.com' }, { nome: 'João Pereira', texto: 'Claro, falo com a Souza amanhã.' }) +
      pessoas('Maria Souza', 'João Pereira', 'Você'),
  );
}

describe('amostra anonimizada do DOM', () => {
  it('não deixa nome, foto, endereço, e-mail nem identificador no HTML nem no relatório', () => {
    paginaComNomes();
    const { html, report } = buildSample(document);
    expect(html).not.toMatch(VAZAMENTOS);
    expect(JSON.stringify(report)).not.toMatch(VAZAMENTOS);
    expect(html).toContain('[PESSOA_1]');
    expect(html).toContain('[PESSOA_2]');
  });

  it('troca o mesmo identificador sempre pelo mesmo marcador, para dar para ver que dois blocos são o mesmo', () => {
    paginaComNomes();
    const { html } = buildSample(document);
    expect(html).toContain('data-participant-id="[id-1]"');
    expect(html).toContain('data-participant-id="[id-2]"');
    expect(html).toContain('data-participant-id="[id-3]"');
  });

  it('esconde o texto da legenda e guarda só o tamanho, mas mantém a estrutura e os rótulos da interface', () => {
    paginaComNomes();
    const { html } = buildSample(document);
    expect(html).toMatch(/\[texto:\d+\]/u);
    expect(html).not.toContain('pode repetir');
    expect(html).toContain('aria-label="Legendas"');
    expect(html).toContain('aria-label="Participantes"');
    expect(html).toContain('role="listitem"');
    expect(html).toContain('class="ind quiet"'); // classes ficam: são o que se procura
  });

  it('não confunde "Você" nem "Teste" com nome de pessoa', () => {
    montar(document, grade(tile('1', 'Teste B'), tile('2', 'Você')) + pessoas('Teste B', 'Você'));
    const { html } = buildSample(document);
    expect(html).toContain('Você');
    expect(html).toContain('[PESSOA_1]'); // "Teste B" inteiro é nome
  });

  it('mascara os nomes extras informados pelo operador', () => {
    montar(document, grade(tile('1', 'Bernardo'), tile('2', 'Fulano')) + '<div id="aviso">Aviso de Beltrano sobre a reunião</div>');
    const { html } = buildSample(document, { extraNames: ['Beltrano'] });
    expect(html).not.toContain('Beltrano');
  });

  it('o relatório traz o censo e os marcadores, sem os nomes', () => {
    paginaComNomes();
    const { report } = buildSample(document, { now: () => 123 });
    expect(report).toMatchObject({ capturedAt: 123, census: { tiles: 3, layoutHint: expect.any(String) } });
    expect(report.markers.length).toBeGreaterThanOrEqual(2);
    expect(report.roots.map((r) => r.label)).toEqual(expect.arrayContaining(['blocos', 'legendas', 'pessoas']));
  });

  it('remove script, estilo e atributos de evento', () => {
    montar(document, grade(tile('1', 'Bernardo', '<script>alert(1)</script><style>.a{}</style><button onclick="x()">ok</button>'), tile('2', 'Ana')));
    const { html } = buildSample(document);
    expect(html).not.toMatch(/<script|<style|onclick|alert/u);
  });
});

describe('Masker', () => {
  it('troca nome, pedaço de nome, e-mail, endereço e código de reunião', () => {
    const m = new Masker(['Maria Souza']);
    expect(m.mask('Maria Souza entrou')).toBe('[PESSOA_1] entrou');
    expect(m.mask('Oi, Souza!')).toBe('Oi, [PESSOA_1]!');
    expect(m.mask('maria.souza@empresa.com')).toBe('[email]');
    expect(m.mask('veja https://meet.google.com/abc-defg-hij')).toBe('veja [url]');
    expect(m.mask('sala abc-defg-hij')).toBe('sala [codigo]');
    expect(m.mask('Mariana')).toBe('Mariana'); // pedaço só vale como palavra inteira
  });

  it('o mais longo vence quando um nome contém outro', () => {
    const m = new Masker(['Ana', 'Ana Paula']);
    expect(m.mask('Ana Paula')).toBe('[PESSOA_1]');
  });
});
