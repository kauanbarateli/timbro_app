// Liga uma `PopupView` ao DOM do popup.html. Não monta HTML: só troca texto, atributos e `hidden`.

import type { PopupView } from "./view";

const $ = <T extends Element>(doc: Document, id: string): T => {
  const element = doc.getElementById(id);
  if (!element) throw new Error(`popup.html sem #${id}`);
  return element as unknown as T;
};

/** `autoLink` é a preferência "Vincular automaticamente"; sem valor para mostrar, a chave fica escondida. */
export function render(doc: Document, view: PopupView, note: string | null, autoLink?: boolean): void {
  $<HTMLElement>(doc, "panel").dataset.state = view.id;
  $<HTMLElement>(doc, "title").textContent = view.title;

  const detail = $<HTMLElement>(doc, "detail");
  detail.textContent = view.detail ?? "";
  detail.hidden = !view.detail;

  $<HTMLElement>(doc, "glyph").dataset.glyph = view.glyph;
  $<SVGUseElement>(doc, "glyph-use").setAttribute("href", `#g-${view.glyph}`);

  const noteElement = $<HTMLElement>(doc, "note");
  noteElement.textContent = note ?? "";
  noteElement.hidden = !note;

  const button = $<HTMLButtonElement>(doc, "primary");
  button.hidden = view.primary === null;
  button.textContent = view.primary?.label ?? "";
  if (view.primary) button.dataset.action = view.primary.action;
  else delete button.dataset.action;

  if (autoLink !== undefined) $<HTMLInputElement>(doc, "auto-link").checked = autoLink;
  $<HTMLElement>(doc, "pref").hidden = autoLink === undefined; // marcada antes de aparecer, para não deslizar ao abrir
}
