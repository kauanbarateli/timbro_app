import { describe, expect, it } from "vitest";

import { meetingCodeFromURL } from "../src/meet-url";

describe("meetingCodeFromURL", () => {
  it.each([
    ["https://meet.google.com/abc-defg-hij", "abc-defg-hij"],
    ["https://meet.google.com/abc-defg-hij?authuser=1", "abc-defg-hij"],
    ["https://meet.google.com/abc-defg-hij/", "abc-defg-hij"],
    ["https://meet.google.com/abc-defg-hij#participantes", "abc-defg-hij"],
  ])("reconhece o código em %s", (url, code) => {
    expect(meetingCodeFromURL(url)).toBe(code);
  });

  it.each([
    ["a página inicial do Meet", "https://meet.google.com/"],
    ["a tela de entrada", "https://meet.google.com/landing"],
    ["uma nova reunião", "https://meet.google.com/new"],
    ["um código fora do formato", "https://meet.google.com/abcdefghij"],
    ["letras maiúsculas", "https://meet.google.com/ABC-DEFG-HIJ"],
    ["outro domínio", "https://meet.example.com/abc-defg-hij"],
    ["um subdomínio disfarçado", "https://meet.google.com.example.org/abc-defg-hij"],
    ["http sem TLS", "http://meet.google.com/abc-defg-hij"],
    ["texto que não é URL", "não é uma url"],
    ["uma URL vazia", ""],
  ])("recusa %s", (_descricao, url) => {
    expect(meetingCodeFromURL(url)).toBeNull();
  });
});
