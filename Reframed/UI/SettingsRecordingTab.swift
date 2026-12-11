import SwiftUI

extension SettingsView {
  var recordingContent: some View {
    Group {
      settingsRow(label: "Capture Quality") {
        SegmentPicker(
          items: CaptureQuality.allCases,
          label: { $0.label },
          selection: Binding(
            get: { options?.captureQuality ?? .standard },
            set: { options?.captureQuality = $0 }
          )
        )
      }

      Text(captureQualityDescription)
        .font(.system(size: FontSize.xs))
        .foregroundStyle(ReframedColors.secondaryText)
        .padding(.top, -10)

      settingsToggle(
        "Retina Capture (Supersample)",
        isOn: Binding(
          get: { options?.retinaCapture ?? false },
          set: { options?.retinaCapture = $0 }
        )
      )

      Text(
        "Doubles capture resolution for better zoom quality. Only enable this on retina displays, otherwise it will result in blurry video."
      )
      .font(.system(size: FontSize.xs))
      .foregroundStyle(ReframedColors.secondaryText)
      .padding(.top, -10)

      settingsToggle(
        "HDR Capture",
        isOn: Binding(
          get: { options?.hdrCapture ?? false },
          set: { options?.hdrCapture = $0 }
        )
      )

      Text(
        "Records in HDR with wider color range and higher brightness. Requires Apple Silicon. Exported videos preserve HDR when played on compatible displays."
      )
      .font(.system(size: FontSize.xs))
      .foregroundStyle(ReframedColors.secondaryText)
      .padding(.top, -10)

      settingsRow(label: "Capture Resolution") {
        Dropdown(
          selectedLabel: (options?.captureResolutionMode ?? .native).label,
          selection: Binding(
            get: { options?.captureResolutionMode ?? .native },
            set: { options?.captureResolutionMode = $0 }
          )
        ) {
          ForEach(CaptureResolutionMode.allCases, id: \.self) { mode in
            Button(mode.label) {
              options?.captureResolutionMode = mode
            }
          }
        }
      }

      if (options?.captureResolutionMode ?? .native) == .custom {
        SliderRow(
          value: Binding(
            get: { Double(options?.captureScalePercent ?? 100) },
            set: { options?.captureScalePercent = Int($0.rounded()) }
          ),
          range: 10...100,
          step: 5,
          formattedValue: "\(options?.captureScalePercent ?? 100)%",
          valueWidth: 48
        )
      }

      if !(options?.captureQuality ?? .standard).isProRes {
        settingsRow(label: "Bitrate") {
          SegmentPicker(
            items: CaptureBitrateMode.allCases,
            label: { $0.label },
            selection: Binding(
              get: { options?.captureBitrateMode ?? .medium },
              set: { options?.captureBitrateMode = $0 }
            )
          )
        }

        Text("Bitrate adapts to frame rate and resolution. Custom sets a fixed target.")
          .font(.system(size: FontSize.xs))
          .foregroundStyle(ReframedColors.secondaryText)
          .padding(.top, -10)

        if (options?.captureBitrateMode ?? .medium) == .custom {
          SliderRow(
            value: Binding(
              get: { Double(options?.captureBitrateMbps ?? 30) },
              set: { options?.captureBitrateMbps = Int($0.rounded()) }
            ),
            range: 2...150,
            step: 1,
            formattedValue: "\(options?.captureBitrateMbps ?? 30) Mbit/s",
            valueWidth: 76
          )
        }
      }

      settingsRow(label: "Frame Rate") {
        SliderRow(
          value: Binding(
            get: { Double(options?.fps ?? 30) },
            set: { options?.fps = Int($0.rounded()) }
          ),
          range: 1...60,
          step: 1,
          formattedValue: "\(options?.fps ?? 30) FPS",
          valueWidth: 56
        )
      }

      settingsRow(label: "Timer Delay") {
        SegmentPicker(
          items: TimerDelay.allCases,
          label: { $0.label },
          selection: Binding(
            get: { options?.timerDelay ?? .none },
            set: { options?.timerDelay = $0 }
          )
        )
      }
    }
  }

  var captureQualityDescription: String {
    switch options?.captureQuality ?? .standard {
    case .standard: "H.265 (HEVC) 10-bit — great quality, smaller files"
    case .high: "ProRes 422 — near-lossless, larger files"
    case .veryHigh: "ProRes 4444 — lossless quality, massive files"
    }
  }
}
