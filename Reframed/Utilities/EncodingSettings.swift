import AVFoundation
import VideoToolbox

enum EncodingSettings {
  nonisolated(unsafe) static let bt709ColorProperties: [String: Any] = [
    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
  ]

  static func exportVideoSettings(
    codec: AVVideoCodecType,
    width: Int,
    height: Int,
    fps: Int,
    isHDR: Bool = false
  ) -> [String: Any] {
    if codec == .proRes4444 || codec == .proRes422 {
      var settings: [String: Any] = [
        AVVideoCodecKey: codec,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
      ]
      if !isHDR {
        settings[AVVideoColorPropertiesKey] = bt709ColorProperties
      }
      return settings
    }
    let pixels = Double(width * height)
    var compressionProperties: [String: Any] = [
      AVVideoMaxKeyFrameIntervalKey: fps,
      AVVideoExpectedSourceFrameRateKey: fps,
    ]
    if codec == .hevc {
      compressionProperties[AVVideoAverageBitRateKey] = pixels * (isHDR ? 7 : 5)
      compressionProperties[AVVideoProfileLevelKey] = kVTProfileLevel_HEVC_Main10_AutoLevel
    } else {
      compressionProperties[AVVideoAverageBitRateKey] = pixels * 7
      compressionProperties[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel
    }
    var settings: [String: Any] = [
      AVVideoCodecKey: codec,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: compressionProperties,
    ]
    if !isHDR {
      settings[AVVideoColorPropertiesKey] = bt709ColorProperties
    }
    return settings
  }

  static func captureVideoSettings(
    quality: CaptureQuality,
    width: Int,
    height: Int,
    fps: Int,
    isWebcam: Bool,
    isHDR: Bool = false,
    bitrateMode: CaptureBitrateMode = .medium,
    bitrateMbps: Int = 30
  ) -> [String: Any] {
    switch quality {
    case .standard:
      let bitrate: Int
      if isWebcam {
        bitrate = width * height * 2
      } else if bitrateMode == .custom {
        bitrate = bitrateMbps * 1_000_000
      } else {
        let fpsScale = min(max(Double(fps) / 30.0, 0.2), 2.0)
        let multiplier = bitrateMode.bitsPerPixel ?? 5
        let effective = isHDR ? max(multiplier, 7) : multiplier
        bitrate = Int(Double(width * height) * effective * fpsScale)
      }
      var settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.hevc,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: bitrate,
          AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel,
          AVVideoExpectedSourceFrameRateKey: fps,
          AVVideoAllowFrameReorderingKey: false,
        ] as [String: Any],
      ]
      if !isHDR {
        settings[AVVideoColorPropertiesKey] = bt709ColorProperties
      }
      return settings
    case .high:
      var settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.proRes422,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
      ]
      if !isHDR {
        settings[AVVideoColorPropertiesKey] = bt709ColorProperties
      }
      return settings
    case .veryHigh:
      var settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.proRes4444,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
      ]
      if !isHDR {
        settings[AVVideoColorPropertiesKey] = bt709ColorProperties
      }
      return settings
    }
  }

  static func aacAudioSettings(bitrate: Int = 320_000, sampleRate: Double = 48000, channelCount: Int = 2) -> [String: Any] {
    [
      AVFormatIDKey: kAudioFormatMPEG4AAC,
      AVNumberOfChannelsKey: channelCount,
      AVSampleRateKey: sampleRate,
      AVEncoderBitRateKey: bitrate,
    ]
  }
}
