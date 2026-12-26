import SwiftUI

struct SideView: View {
    @Bindable var model: SideModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Toggle("RX", isOn: $model.rxOpen)
                Toggle("TX", isOn: $model.txOpen)
                Toggle("P/CW", isOn: $model.pcwOpen)
                Toggle("PHNE", isOn: $model.phoneOpen)
                Toggle("EQ", isOn: $model.eqOpen)
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .buttonSizing(.flexible)
            .padding(7)

            ScrollView {
                VStack(spacing: 0) {
                    if model.rxOpen, let rx = model.rx {
                        RxView(model: rx, signal: model.meters.signal)
                            .id(ObjectIdentifier(rx))
                    }
                    if model.txOpen {
                        Divider()
                        LevelMeter(.power, model.meters.power)
                        LevelMeter(.swr, model.meters.swr)
                        TxView(model: model.tx).frame(minHeight: 121)
                    }
                    if model.pcwOpen, let rx = model.rx {
                        Divider()
                        if rx.mode == "CW" {
                            LevelMeter(.alc, model.meters.alc)
                            CWView(model: model.cw).frame(minHeight: 181)
                        } else {
                            LevelMeter(.mic, model.meters.mic)
                            LevelMeter(.compression, model.meters.compression)
                            PCWView(model: model.pcw).frame(minHeight: 146)
                        }
                    }
                    if model.phoneOpen {
                        PhoneView(model: model.phone).frame(minHeight: 210)
                    }
                    if model.eqOpen {
                        EqView(model: model.eq).frame(minHeight: 210)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(width: 311)
    }
}
