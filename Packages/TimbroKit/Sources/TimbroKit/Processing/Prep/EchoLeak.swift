import Accelerate
import Foundation

/// Se o microfone ouviu o alto-falante (ticket 41). Só com vazamento o cancelador age: sem eco para
/// tirar, ele só pode mexer na fala própria (com fones e áudio degradado, piorava-a quase 5 pontos).
///
/// O eco é a faixa da reunião repetida no microfone, atrasada e filtrada pela sala: as duas formas
/// de onda se correspondem num atraso fixo, mesmo com a pessoa falando por cima, e vozes diferentes
/// não se correspondem. As duas faixas passam por um passa-altas de 300 Hz (o zumbido da rede pode
/// estar nas duas), e nas janelas de 1 s em que a reunião tem som soma-se a correlação para cada
/// atraso do microfone, de −50 a 500 ms. A cada 20 dessas janelas, o maior valor, normalizado pela
/// energia das duas, diz quanto do microfone é a reunião.
enum EchoLeak {
  /// A partir deste valor há vazamento (o meio do intervalo medido entre gravações com e sem fones).
  static let threshold = 0.05

  private static let window = Int(TrackFormat.sampleRate)
  /// Quanto o microfone pode estar adiantado, pelo desencontro das duas faixas.
  private static let lead = window / 20
  private static let longestDelay = window / 2
  private static let lags = lead + longestDelay + 1
  private static let windowsPerBlock = 20
  /// A potência (−60 dBFS) abaixo da qual a reunião está calada naquela janela.
  private static let quiet = 1e-6
  private static let cutoff = 300.0

  static func detects(microphone: URL, reference: URL, referenceStart: TimeInterval) async throws
    -> Bool
  {
    try await score(
      microphone: microphone, reference: reference, referenceStart: referenceStart,
      enough: threshold) >= threshold
  }

  /// O maior valor entre os blocos, de 0 a 1; 0 quando a reunião quase não tem som. O quadro 0 do
  /// microfone é o instante `referenceStart` da referência. Com `enough`, para no primeiro bloco que
  /// o alcança.
  @concurrent static func score(
    microphone: URL, reference: URL, referenceStart: TimeInterval = 0, enough: Double? = nil
  ) async throws -> Double {
    var near = try FilteredTrack(url: microphone)
    var far = try FilteredTrack(url: reference)
    let offset = Int((max(0, referenceStart) * TrackFormat.sampleRate).rounded())
    let correlator = try Correlator()
    var block = Block()
    var best = 0.0
    var position = 0
    while position < near.length {
      try Task.checkCancellation()
      let played = try far.samples(from: position + offset, count: window)
      if vDSP.meanSquare(played) >= Float(quiet) {
        let heard = try near.samples(from: position - lead, count: window + lags - 1)
        block.add(played, heard, using: correlator)
      }
      position += window
      let ended = position >= near.length
      guard block.windows == windowsPerBlock || ended else { continue }
      // Com menos de meio bloco, vozes que não se correspondem podem parecer que sim.
      if block.windows >= windowsPerBlock / 2 {
        best = max(best, block.score)
        if let enough, best >= enough { break }
      }
      block = Block()
    }
    return best
  }

  /// A soma, por atraso, do que a reunião e o microfone têm em comum.
  private struct Block {
    var windows = 0
    private var cross = [Double](repeating: 0, count: lags)
    private var played = 0.0
    private var heard = [Double](repeating: 0, count: lags)

    /// `reference` é uma janela da reunião; `microphone` começa `lead` quadros antes dela e vai até
    /// o maior atraso depois.
    mutating func add(_ reference: [Float], _ microphone: [Float], using correlator: Correlator) {
      windows += 1
      let products = correlator.correlate(reference, with: microphone)
      var energy = [Double](repeating: 0, count: microphone.count + 1)
      for index in microphone.indices {
        energy[index + 1] = energy[index] + Double(microphone[index] * microphone[index])
      }
      for lag in 0..<lags {
        cross[lag] += Double(products[lag])
        heard[lag] += energy[lag + window] - energy[lag]
      }
      played += reference.reduce(0) { $0 + Double($1 * $1) }
    }

    var score: Double {
      var best = 0.0
      for lag in 0..<lags where heard[lag] > 1e-9 && played > 0 {
        best = max(best, abs(cross[lag]) / (played * heard[lag]).squareRoot())
      }
      return min(1, best)
    }
  }

  /// A correlação de uma janela com um trecho mais longo, pela transformada de Fourier.
  private final class Correlator {
    private static let size = 32_768
    private let forward: vDSP_DFT_Setup
    private let inverse: vDSP_DFT_Setup

    init() throws {
      guard let forward = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(Self.size), .FORWARD),
        let inverse = vDSP_DFT_zop_CreateSetup(forward, vDSP_Length(Self.size), .INVERSE)
      else { throw TrackWriterError.invalidFormat }
      self.forward = forward
      self.inverse = inverse
    }

    deinit {
      vDSP_DFT_DestroySetup(inverse)
      vDSP_DFT_DestroySetup(forward)
    }

    /// `Σ x[t]·y[t+k]`, para cada atraso `k` até `lags`.
    func correlate(_ x: [Float], with y: [Float]) -> [Float] {
      let (a, b) = transform(x, forward)
      let (c, d) = transform(y, forward)
      var real = [Float](repeating: 0, count: Self.size)
      var imaginary = real
      for index in 0..<Self.size {
        real[index] = a[index] * c[index] + b[index] * d[index]
        imaginary[index] = a[index] * d[index] - b[index] * c[index]
      }
      var result = real
      var discarded = real
      vDSP_DFT_Execute(inverse, real, imaginary, &result, &discarded)
      return vDSP.divide(Array(result[0..<lags]), Float(Self.size))
    }

    private func transform(_ samples: [Float], _ setup: vDSP_DFT_Setup) -> ([Float], [Float]) {
      var padded = samples
      padded += [Float](repeating: 0, count: Self.size - samples.count)
      let zeros = [Float](repeating: 0, count: Self.size)
      var real = zeros
      var imaginary = zeros
      vDSP_DFT_Execute(setup, padded, zeros, &real, &imaginary)
      return (real, imaginary)
    }
  }

  /// Uma faixa passada pelo filtro e lida em ordem, da qual se pedem trechos cada vez mais à
  /// frente. Fora da faixa, silêncio.
  private struct FilteredTrack {
    private var reader: TrackReader
    private var filter = HighPassFilter(cutoff: cutoff)
    private var buffer: [Float] = []
    /// O quadro da faixa em `buffer[0]`.
    private var first = 0
    let length: Int

    init(url: URL) throws {
      reader = try TrackReader(url: url)
      length = reader.length
    }

    mutating func samples(from start: Int, count: Int) throws -> [Float] {
      let end = start + count
      while first + buffer.count < min(end, length), var block = try reader.next() {
        filter.process(&block)
        buffer += block
        // O que ficou para trás não volta a ser pedido.
        let past = min(max(0, start - first), buffer.count)
        buffer.removeFirst(past)
        first += past
      }
      return (start..<end).map { frame in
        buffer.indices.contains(frame - first) ? buffer[frame - first] : 0
      }
    }
  }
}
