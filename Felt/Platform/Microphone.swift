import AVFoundation
import os

// One encoder per input format, used only on the capture queue.
final class PCMEncoder {
  private let converter: AVAudioConverter
  var format: AVAudioFormat { converter.inputFormat }
  private let buffer: AVAudioPCMBuffer
  init(format: AVAudioFormat) throws {
    guard format.sampleRate > 0, format.channelCount > 0,
      let output = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: false),
      let converter = AVAudioConverter(from: format, to: output),
      let buffer = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: 8192)
    else { throw AudioProblem.format }
    self.converter = converter
    self.buffer = buffer
    converter.primeMethod = .none
  }
  func convert(_ input: AVAudioPCMBuffer) throws -> Packet {
    var used = false
    var failure: NSError?
    buffer.frameLength = 0
    let status = converter.convert(to: buffer, error: &failure) { _, flag in
      if used {
        flag.pointee = .noDataNow
        return nil
      }
      used = true
      flag.pointee = .haveData
      return input
    }
    guard status != .error, let samples = buffer.int16ChannelData?[0] else {
      throw AudioProblem.format
    }
    let count = Int(buffer.frameLength)
    var sum = 0.0
    for i in 0..<count {
      let v = Double(samples[i]) / 32768
      sum += v * v
    }
    let rms = sqrt(sum / Double(max(1, count)))
    let level = min(1, max(0, (rms - 0.0005) * 10))
    return Packet(pcm: Data(bytes: samples, count: count * 2), level: sqrt(level))
  }
}
enum AudioProblem: Error { case format, queueFull, device }

@MainActor final class Microphone {
  private var capture: AudioCapture?
  private(set) var activeID: String?

  static func devices() -> [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(
      deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified
    ).devices
  }

  func start(uid: String) throws -> AudioFeed {
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
      throw AudioProblem.device
    }
    let device = uid.isEmpty ? AVCaptureDevice.default(for: .audio) : AVCaptureDevice(uniqueID: uid)
    guard let device, device.hasMediaType(.audio), device.isConnected else {
      throw AudioProblem.device
    }
    stop()
    let (feed, sink) = AudioFeed.makeStream(bufferingPolicy: .bufferingOldest(180))
    let capture = AudioCapture(sink: sink)
    activeID = device.uniqueID
    self.capture = capture
    capture.start(uid: device.uniqueID)
    return feed
  }

  func stop() {
    capture?.stop()
    capture = nil
    activeID = nil
  }
}

// Configuration, delivery, conversion and teardown run on the same serial queue.
// The stop flag and stream continuation can also be accessed by the UI.
private final class AudioCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate,
  @unchecked Sendable
{
  private let queue = DispatchQueue(label: "com.signcl.felt.capture", qos: .userInitiated)
  private let stopped = OSAllocatedUnfairLock(initialState: false)
  private let sink: AudioFeed.Continuation
  private var session: AVCaptureSession?
  private var encoder: PCMEncoder?
  init(sink: AudioFeed.Continuation) { self.sink = sink }

  func start(uid: String) {
    queue.async { [self] in
      guard !stopped.withLock({ $0 }) else { return }
      do {
        guard let device = AVCaptureDevice(uniqueID: uid), device.isConnected else {
          throw AudioProblem.device
        }
        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw AudioProblem.device }
        session.addInput(input)
        let output = AVCaptureAudioDataOutput()
        guard session.canAddOutput(output) else { throw AudioProblem.device }
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        guard !stopped.withLock({ $0 }) else { return }
        self.session = session
        session.startRunning()
        if !session.isRunning { throw AudioProblem.device }
      } catch { sink.finish(throwing: AudioProblem.device) }
    }
  }

  func stop() {
    stopped.withLock { $0 = true }
    sink.finish()
    queue.async { [self] in
      session?.stopRunning()
      session = nil
      encoder = nil
    }
  }

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sample: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard !stopped.withLock({ $0 }), sample.isValid, sample.numSamples > 0 else { return }
    do {
      guard let description = sample.formatDescription else { throw AudioProblem.format }
      let format = AVAudioFormat(cmAudioFormatDescription: description)
      if encoder?.format != format { encoder = try PCMEncoder(format: format) }
      guard let encoder,
        let buffer = AVAudioPCMBuffer(
          pcmFormat: format, frameCapacity: AVAudioFrameCount(sample.numSamples))
      else { throw AudioProblem.format }
      buffer.frameLength = buffer.frameCapacity
      guard
        CMSampleBufferCopyPCMDataIntoAudioBufferList(
          sample, at: 0, frameCount: Int32(sample.numSamples), into: buffer.mutableAudioBufferList)
          == noErr
      else { throw AudioProblem.format }
      let frame = try encoder.convert(buffer)
      guard !frame.pcm.isEmpty else { return }
      if case .dropped = sink.yield(frame) { sink.finish(throwing: AudioProblem.queueFull) }
    } catch { sink.finish(throwing: error) }
  }
}
