@preconcurrency import AVFoundation
import Foundation
import Logging

final class MicrophoneCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
  private var captureSession: AVCaptureSession?
  private var audioWriter: AudioTrackWriter?
  private let logger = Logger(label: "eu.jankuri.reframed.microphone-capture")
  private var isPaused = false
  private let verifyQueue = DispatchQueue(label: "eu.jankuri.reframed.mic-verify", qos: .userInteractive)
  private var firstSampleContinuation: CheckedContinuation<Void, any Error>?
  private var hasReportedSampleError = false
  var onDisconnected: (@Sendable () -> Void)?

  override init() {
    super.init()
  }

  func startAndVerify(deviceId: String) async throws {
    let granted = await AVCaptureDevice.requestAccess(for: .audio)
    guard granted else {
      logger.error("Microphone permission denied")
      throw CaptureError.permissionDenied
    }

    let discovery = AVCaptureDevice.DiscoverySession(
      deviceTypes: [.microphone],
      mediaType: .audio,
      position: .unspecified
    )
    guard let device = discovery.devices.first(where: { $0.uniqueID == deviceId }) else {
      logger.error("Microphone device not found: \(deviceId)")
      throw CaptureError.microphoneNotFound
    }

    let session = AVCaptureSession()
    let input = try AVCaptureDeviceInput(device: device)
    guard session.canAddInput(input) else {
      throw CaptureError.microphoneNotFound
    }
    session.addInput(input)

    let desc = device.activeFormat.formatDescription
    let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee
    let nativeRate = asbd?.mSampleRate ?? 48000
    let nativeChannels = Int(asbd?.mChannelsPerFrame ?? 1)

    let output = AVCaptureAudioDataOutput()
    if nativeRate != 48000 || nativeChannels > 2 {
      output.audioSettings = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: 48000,
        AVNumberOfChannelsKey: nativeChannels,
        AVLinearPCMBitDepthKey: 32,
        AVLinearPCMIsFloatKey: true,
        AVLinearPCMIsNonInterleaved: false,
      ]
    }
    output.setSampleBufferDelegate(self, queue: verifyQueue)
    guard session.canAddOutput(output) else {
      throw CaptureError.microphoneNotFound
    }
    session.addOutput(output)

    logger.info("Microphone native format: sampleRate=\(nativeRate) channels=\(nativeChannels)")

    session.startRunning()
    self.captureSession = session

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(sessionWasInterrupted),
      name: AVCaptureSession.wasInterruptedNotification,
      object: session
    )

    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      self.verifyQueue.async {
        self.firstSampleContinuation = continuation
      }
      DispatchQueue.global().asyncAfter(deadline: .now() + 5.0) { [weak self] in
        guard let weakSelf = self else { return }
        weakSelf.verifyQueue.async {
          if let cont = weakSelf.firstSampleContinuation {
            weakSelf.firstSampleContinuation = nil
            cont.resume(throwing: CaptureError.microphoneStreamFailed)
          }
        }
      }
    }

    logger.info("Microphone verified: \(device.localizedName)")
  }

  func attachWriter(_ writer: AudioTrackWriter) {
    verifyQueue.sync {
      self.audioWriter = writer
    }
    if let output = captureSession?.outputs.first as? AVCaptureAudioDataOutput {
      output.setSampleBufferDelegate(self, queue: writer.queue)
    }
  }

  func pause() {
    guard let writer = audioWriter else { return }
    writer.queue.async {
      self.isPaused = true
    }
  }

  func resume() {
    guard let writer = audioWriter else { return }
    writer.queue.async {
      self.isPaused = false
    }
  }

  func stop() {
    NotificationCenter.default.removeObserver(self, name: AVCaptureSession.wasInterruptedNotification, object: captureSession)
    captureSession?.stopRunning()
    captureSession = nil
    onDisconnected = nil
    logger.info("Microphone capture stopped")
  }

  @objc private func sessionWasInterrupted(_ notification: Notification) {
    logger.warning("Microphone session interrupted — device likely disconnected")
    onDisconnected?()
  }

  func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
    guard !isPaused else { return }
    let continuation = firstSampleContinuation
    firstSampleContinuation = nil
    guard continuation != nil || audioWriter != nil else { return }

    do {
      let sample = try Self.recordingSample(sampleBuffer)
      if let continuation {
        continuation.resume()
      } else {
        audioWriter?.appendSample(sample)
      }
    } catch {
      if !hasReportedSampleError {
        logger.error("Failed to prepare microphone samples: \(error)")
        hasReportedSampleError = true
      }
      continuation?.resume(throwing: error)
    }
  }

  static func recordingSample(_ sample: CMSampleBuffer) throws -> CMSampleBuffer {
    guard let format = sample.formatDescription?.audioStreamBasicDescription else {
      throw CaptureError.microphoneStreamFailed
    }
    let channels = Int(format.mChannelsPerFrame)
    guard channels > 2 else { return sample }

    let frameCount = sample.numSamples
    guard frameCount > 0, format.mFormatID == kAudioFormatLinearPCM,
      format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32,
      let monoFormat = AVAudioFormat(standardFormatWithSampleRate: format.mSampleRate, channels: 1),
      let mono = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: AVAudioFrameCount(frameCount)),
      let monoSamples = mono.floatChannelData?[0]
    else {
      throw CaptureError.microphoneStreamFailed
    }
    mono.frameLength = AVAudioFrameCount(frameCount)
    monoSamples.initialize(repeating: 0, count: frameCount)

    try sample.withAudioBufferList { buffers, _ in
      for buffer in buffers {
        let stride = Int(buffer.mNumberChannels)
        guard let data = buffer.mData, Int(buffer.mDataByteSize) >= frameCount * stride * MemoryLayout<Float>.size else {
          throw CaptureError.microphoneStreamFailed
        }
        let input = data.assumingMemoryBound(to: Float.self)
        for frame in 0..<frameCount {
          for channel in 0..<stride {
            monoSamples[frame] += input[frame * stride + channel]
          }
        }
      }
    }
    for frame in 0..<frameCount {
      monoSamples[frame] /= Float(channels)
    }

    let mixed = try CMSampleBuffer(
      dataBuffer: nil,
      dataReady: false,
      formatDescription: monoFormat.formatDescription,
      numSamples: frameCount,
      presentationTimeStamp: sample.presentationTimeStamp,
      packetDescriptions: [],
      makeDataReadyHandler: { _ in noErr }
    )
    guard
      CMSampleBufferSetDataBufferFromAudioBufferList(
        mixed,
        blockBufferAllocator: kCFAllocatorDefault,
        blockBufferMemoryAllocator: kCFAllocatorDefault,
        flags: 0,
        bufferList: mono.audioBufferList
      ) == noErr, CMSampleBufferSetDataReady(mixed) == noErr
    else {
      throw CaptureError.microphoneStreamFailed
    }
    return mixed
  }

}
