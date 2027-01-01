// Maps incoming meter readings to positions on the scales used in the sidebar.

import SwiftUI
import xLib6000

// Observe each meter independently so samples do not invalidate the control panels.
@MainActor @Observable
final class MeterReading {
    var value: Double
    var peak: Double?

    init(_ value: Double) { self.value = value }
}

@MainActor
final class SideMeters {
    let signal = MeterReading(-127)
    let power = MeterReading(0)
    let swr = MeterReading(1)
    let alc = MeterReading(0)
    let mic = MeterReading(-40)
    let compression = MeterReading(0)

    func update(_ meter: Meter, radio: Radio, slice: xLib6000.Slice?) {
        let value = Double(meter.value)
        guard value.isFinite else { return }
        switch meter.name {
        case Meter.ShortName.signalPassband.rawValue:
            guard meter.group.objectId == slice?.id else { return }
            signal.value = value > -73 ? (value + 73) * 0.6 - 73 : value
        case Meter.ShortName.powerForward.rawValue:
            power.value = Double(meter.value.powerFromDbm)
        case Meter.ShortName.swr.rawValue:
            swr.value = value
        case Meter.ShortName.voltageHwAlc.rawValue:
            alc.value = value
        case Meter.ShortName.microphoneAverage.rawValue, Meter.ShortName.microphonePeak.rawValue:
            let show = radio.interlock?.state == "TRANSMITTING" || radio.transmit?.metInRxEnabled == true
            if meter.name == Meter.ShortName.microphonePeak.rawValue {
                mic.peak = show ? value : -40
            } else {
                mic.value = show ? value : -40
            }
        case Meter.ShortName.postClipper.rawValue:
            compression.value = radio.interlock?.state == "TRANSMITTING" && value > -30 ? value : 0
        default:
            break
        }
    }
}

struct LevelMeter: View {
    struct Configuration {
        let title: String
        let start: Double
        let end: Double
        let warning: Double
        let labels: [String]
    }

    enum Scale {
        case power, swr, mic, compression, alc, signal

        var configuration: Configuration {
            switch self {
            case .power: .init(title: "RF Pwr", start: 0, end: 120, warning: 100, labels: ["0", "", "", "", "40", "", "", "", "80", "", "100", "", "120"])
            case .swr: .init(title: "SWR", start: 1, end: 3, warning: 2.5, labels: ["1", "", "1.5", "", "", "", "2.5", "", "3"])
            case .mic: .init(title: "Level", start: -40, end: 5, warning: 0, labels: ["-40dB", "", "-30", "", "", "", "-10", "", "0", ""])
            case .compression: .init(title: "Compression", start: -25, end: 0, warning: 1, labels: ["-25dB", "", "", "", "", "0"])
            case .alc: .init(title: "ALC", start: 0, end: 100, warning: 100, labels: ["0", "", "", "", "", "100"])
            case .signal: .init(title: "Signal", start: -127, end: -43, warning: -73, labels: ["", "1", "", "3", "", "5", "", "7", "", "9", "", "+20", "", "+40", ""])
            }
        }
    }

    let scale: Scale
    let reading: MeterReading

    init(_ scale: Scale, _ reading: MeterReading) {
        self.scale = scale
        self.reading = reading
    }

    var body: some View {
        let config = scale.configuration
        ZStack(alignment: .top) {
            Rectangle()
                .fill(.white.opacity(0.15))
                .frame(height: 10)
                .offset(y: 16)
            MeterBar(config: config, reversed: scale == .compression, reading: reading)
            // The ticks overlap the bar and peak, so keep the scale in front.
            MeterScale(config: config, showTitle: scale != .signal)
        }
        .frame(height: scale == .signal ? 28 : 39)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(.black)
    }
}

private struct MeterBar: View {
    let config: LevelMeter.Configuration
    let reversed: Bool
    let reading: MeterReading

    var body: some View {
        let value = reading.value
        let peak = reading.peak
        Canvas { context, size in
            let width = size.width
            func position(_ number: Double) -> CGFloat {
                width * max(0, min(1, (number - config.start) / (config.end - config.start)))
            }
            let x = position(value)
            let limit = position(config.warning)
            let start = reversed ? x : 0
            let end = reversed ? width : min(x, limit)
            context.fill(Path(CGRect(x: start, y: 16, width: end - start, height: 10)), with: .color(.green))
            if x > limit {
                context.fill(Path(CGRect(x: limit, y: 16, width: x - limit, height: 10)), with: .color(.red))
            }
            if let peak {
                context.fill(Path(CGRect(x: position(peak) - 1, y: 15, width: 2, height: 12)), with: .color(.yellow))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: config.title))
        .accessibilityValue(Text(value, format: .number.precision(.fractionLength(1))))
    }
}

private struct MeterScale: View {
    let config: LevelMeter.Configuration
    let showTitle: Bool

    var body: some View {
        Canvas { context, size in
            let width = size.width
            for (index, label) in config.labels.enumerated() {
                let tick = width * CGFloat(index) / CGFloat(config.labels.count - 1)
                context.fill(Path(CGRect(x: tick, y: 13, width: 1, height: 5)), with: .color(.white))
                guard !label.isEmpty else { continue }
                let anchor: UnitPoint = tick == 0 ? .leading : (tick == width ? .trailing : .center)
                context.draw(Text(verbatim: label).font(.caption2).foregroundStyle(.white),
                             at: CGPoint(x: tick, y: 6), anchor: anchor)
            }
            if showTitle {
                context.draw(Text(verbatim: config.title).font(.caption.bold()).foregroundStyle(.yellow),
                             at: CGPoint(x: width / 2, y: 33))
            }
        }
        .accessibilityHidden(true)
    }
}
