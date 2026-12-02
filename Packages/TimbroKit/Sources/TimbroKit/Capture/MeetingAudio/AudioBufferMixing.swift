import CoreAudio
import Foundation

/// Mistura os canais de um `AudioBufferList` Float32 (intercalado ou não) em mono.
func monoMix(_ list: UnsafeMutableAudioBufferListPointer, frames: Int? = nil) -> [Float] {
  guard list.count > 0 else { return [] }
  let totalChannels = list.reduce(0) { $0 + Int($1.mNumberChannels) }
  guard totalChannels > 0 else { return [] }
  let first = list[0]
  let frameCount =
    frames ?? Int(first.mDataByteSize)
    / (MemoryLayout<Float>.size * max(1, Int(first.mNumberChannels)))
  guard frameCount > 0 else { return [] }
  var mono = [Float](repeating: 0, count: frameCount)
  for buffer in list {
    guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
    let channels = max(1, Int(buffer.mNumberChannels))
    let available = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
    let count = min(frameCount, available)
    for channel in 0..<channels {
      for index in 0..<count { mono[index] += data[index * channels + channel] }
    }
  }
  if totalChannels > 1 {
    let scale = 1 / Float(totalChannels)
    for index in 0..<frameCount { mono[index] *= scale }
  }
  return mono
}
