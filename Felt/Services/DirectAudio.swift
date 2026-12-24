import Foundation

/// Mono 16 kHz signed PCM from PCMEncoder. Keep at most one five-minute capture plus its final packet.
struct DirectAudio {
  private static let bytesPerSecond = 32_000
  private static let limit = 301 * bytesPerSecond
  private(set) var pcm = Data()
  private(set) var byteCount = 0

  mutating func drain() -> Data {
    defer { pcm = Data() }
    return pcm
  }

  mutating func append(_ packet: Packet) throws {
    guard packet.pcm.count.isMultiple(of: 2), packet.pcm.count <= Self.limit - byteCount
    else { throw AudioProblem.format }
    byteCount += packet.pcm.count
    pcm.append(packet.pcm)
  }

  static func wav(_ data: Data) throws -> Data {
    guard !data.isEmpty, data.count.isMultiple(of: 2), data.count <= limit else {
      throw AudioProblem.format
    }
    var output = Data()
    func number<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { output.append(contentsOf: $0) }
    }
    output.append(contentsOf: "RIFF".utf8)
    number(UInt32(data.count + 36))
    output.append(contentsOf: "WAVEfmt ".utf8)
    number(UInt32(16))
    number(UInt16(1))
    number(UInt16(1))
    number(UInt32(bytesPerSecond / 2))
    number(UInt32(bytesPerSecond))
    number(UInt16(2))
    number(UInt16(16))
    output.append(contentsOf: "data".utf8)
    number(UInt32(data.count))
    output.append(data)
    return output
  }
}
