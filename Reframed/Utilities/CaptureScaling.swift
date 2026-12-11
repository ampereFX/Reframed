import Foundation

enum CaptureScaling {
  static func dimensions(
    nativeWidth: Int,
    nativeHeight: Int,
    mode: CaptureResolutionMode,
    scalePercent: Int
  ) -> (width: Int, height: Int) {
    guard nativeWidth > 0, nativeHeight > 0 else { return (nativeWidth, nativeHeight) }
    let targetWidth: Int
    switch mode {
    case .native:
      return (nativeWidth, nativeHeight)
    case .uhd4k, .qhd1440, .fhd1080:
      guard let preset = mode.targetWidth else { return (nativeWidth, nativeHeight) }
      targetWidth = preset
    case .custom:
      targetWidth = Int(Double(nativeWidth) * Double(scalePercent) / 100.0)
    }
    guard targetWidth > 0, targetWidth < nativeWidth else { return (nativeWidth, nativeHeight) }
    let targetHeight = Int(Double(targetWidth) * Double(nativeHeight) / Double(nativeWidth))
    return (targetWidth, max(2, targetHeight))
  }
}
