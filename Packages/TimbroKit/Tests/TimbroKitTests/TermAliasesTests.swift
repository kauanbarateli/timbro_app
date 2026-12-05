import Foundation
import Testing

@testable import TimbroKit

/// As regras do "ouvido como" (ticket 37), sozinhas.
@MainActor
@Suite("Termos preferidos: ouvido como")
struct TermAliasesTests {
  private func corrector(_ entries: String) -> TermAliases {
    TermAliases(instructions: LocalInstructions(terms: LocalInstructions.terms(from: entries)))
  }

  private func fixed(_ text: String, with entries: String) -> String {
    corrector(entries).apply(to: text).text
  }

  @Test("o campo aceita os apelidos entre parênteses, e só o termo vai ao motor")
  func parsing() {
    let instructions = LocalInstructions(
      terms: LocalInstructions.terms(
        from: "Auralink (ouvido como Or Link, Aura Link); Quixaba\n"
          + "Thaís Vasconcellos (Ouvida como: Taís Vasconcelos)\nVercel (hospedagem)"))
    #expect(
      instructions.vocabulary == [
        "Auralink", "Quixaba", "Thaís Vasconcellos", "Vercel (hospedagem)",
      ])
    #expect(
      instructions.preferredTerms == [
        PreferredTerm(term: "Auralink", heardAs: ["Or Link", "Aura Link"]),
        PreferredTerm(term: "Quixaba"),
        PreferredTerm(term: "Thaís Vasconcellos", heardAs: ["Taís Vasconcelos"]),
        PreferredTerm(term: "Vercel (hospedagem)"),
      ])
  }

  @Test("o parêntese que falta fechar ainda vale")
  func openParenthesis() {
    let instructions = LocalInstructions(
      terms: LocalInstructions.terms(from: "Auralink (ouvido como Or Link, Aura Link"))
    #expect(
      instructions.preferredTerms == [
        PreferredTerm(term: "Auralink", heardAs: ["Or Link", "Aura Link"])
      ])
  }

  @Test("só palavra inteira, sem diferença de maiúsculas, com qualquer espaço")
  func wholeWords() {
    let entries = "Auralink (ouvido como or link)"
    #expect(fixed("O OR   Link caiu. Or\nLink!", with: entries) == "O Auralink caiu. Auralink!")
    #expect(fixed("Orlink, for linkar, or links", with: entries) == "Orlink, for linkar, or links")
    #expect(
      fixed("o or-link e o motor or link.com", with: entries) == "o or-link e o motor or link.com")
  }

  @Test("um hífen, um ponto ou um apóstrofo juntam a palavra à vizinha")
  func compounds() {
    let entries = "Zéfiro (ouvido como Zefir)"
    #expect(
      fixed("marco-zefir, zefir-um, v1.zefir", with: entries) == "marco-zefir, zefir-um, v1.zefir")
    #expect(fixed("\"zefir\", disse.", with: entries) == "\"Zéfiro\", disse.")
  }

  @Test("os acentos contam, e a escrita do termo é a da pessoa")
  func accents() {
    #expect(fixed("A Thaís e a Thais", with: "Taíssa (ouvido como Thais)") == "A Thaís e a Taíssa")
    #expect(fixed("o quixaba", with: "Quixaba (ouvido como quixaba)") == "o Quixaba")
    // Um texto decomposto (NFD) casa com o apelido composto.
    #expect(fixed("vece\u{0301}l", with: "Vercel (ouvido como vecél)") == "Vercel")
  }

  @Test("o apelido mais longo ganha")
  func longestWins() {
    let entries = "Link (ouvido como Linque)\nAuralink Pro (ouvido como Or Linque)"
    #expect(fixed("o Or Linque", with: entries) == "o Auralink Pro")
  }

  @Test("um termo já escrito certo não muda; o apelido que o contém, sim")
  func correctTermsStay() {
    let entries =
      "Banco Kaura\nAuralink (ouvido como Kaura)\nOrbitrack (ouvido como Banco Kaura Track)"
    #expect(fixed("o Banco Kaura", with: entries) == "o Banco Kaura")
    #expect(fixed("a Kaura", with: entries) == "a Auralink")
    #expect(fixed("no Banco Kaura Track", with: entries) == "no Orbitrack")
  }

  @Test("um apelido repetido em dois termos fica no primeiro; igual ao termo não faz nada")
  func repeatedAlias() {
    let aliases = corrector("Auralink (ouvido como Kaura)\nVexora (ouvido como kaura, Vexora)")
    #expect(aliases.apply(to: "a Kaura e a vexora").text == "a Auralink e a vexora")
    #expect(aliases.ignored.map(\.alias) == ["kaura", "Vexora"])
  }

  @Test("uma palavra comum sozinha não troca nada; uma expressão ou um erro de grafia, sim")
  func commonWords() {
    let aliases = corrector("Caracará (ouvido como cara, Embargo, cara a cara, Kishaba)")
    #expect(
      aliases.apply(to: "o cara disse: cara a cara, sem embargo da Kishaba").text
        == "o cara disse: Caracará, sem embargo da Caracará")
    #expect(aliases.ignored.map(\.alias) == ["cara", "Embargo"])
    #expect(aliases.ignored.allSatisfy { $0.reason == .commonWord })
  }

  @Test("o dicionário do Mac separa a palavra comum do nome ouvido errado")
  func systemDictionary() {
    let portuguese = Locale(identifier: "pt-BR")
    #expect(SystemDictionary.isCommonWord("Professora", language: portuguese))
    #expect(!SystemDictionary.isCommonWord("Kishaba", language: portuguese))
    #expect(
      SystemDictionary.dictionary(for: portuguese, available: ["en", "pt_BR", "pt_PT"]) == "pt_BR")
    #expect(
      SystemDictionary.dictionary(for: Locale(identifier: "en-US"), available: ["en"]) == "en")
    #expect(SystemDictionary.dictionary(for: Locale(identifier: "ja-JP"), available: ["en"]) == nil)
  }

  @Test("cada troca fica registrada, e sem apelidos nada muda")
  func replacements() {
    let result = corrector("Auralink (ouvido como Or Link)").apply(to: "Or Link e or link.")
    #expect(
      result.replacements == [
        TermReplacement(heard: "Or Link", term: "Auralink"),
        TermReplacement(heard: "or link", term: "Auralink"),
      ])
    #expect(corrector("Auralink").apply(to: "Or Link").replacements.isEmpty)
  }
}
