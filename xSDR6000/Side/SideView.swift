// Tracks which receiver, transmitter, and audio panels are open in the sidebar.

import SwiftUI
import xLib6000

// MARK: - Side view

struct SideView: View {
    let model: SideModel
    @AppStorage(AppPreferences.sideRxOpen.key) private var rxOpen = AppPreferences.sideRxOpen.defaultValue
    @AppStorage(AppPreferences.sideTxOpen.key) private var txOpen = AppPreferences.sideTxOpen.defaultValue
    @AppStorage(AppPreferences.sidePcwOpen.key) private var pcwOpen = AppPreferences.sidePcwOpen.defaultValue
    @AppStorage(AppPreferences.sidePhneOpen.key) private var phoneOpen = AppPreferences.sidePhneOpen.defaultValue
    @AppStorage(AppPreferences.sideEqOpen.key) private var eqOpen = AppPreferences.sideEqOpen.defaultValue

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Toggle("RX", isOn: $rxOpen)
                Toggle("TX", isOn: $txOpen)
                Toggle("P/CW", isOn: $pcwOpen)
                Toggle("PHNE", isOn: $phoneOpen)
                Toggle("EQ", isOn: $eqOpen)
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .buttonSizing(.flexible)
            .padding(7)

            ScrollView {
                VStack(spacing: 0) {
                    if rxOpen, let rx = model.rx {
                        RxView(model: rx, signal: model.meters.signal)
                            .id(ObjectIdentifier(rx))
                    }
                    if txOpen {
                        Divider()
                        LevelMeter(.power, model.meters.power)
                        LevelMeter(.swr, model.meters.swr)
                        TxView(model: model.tx).frame(minHeight: 121)
                    }
                    if pcwOpen, let rx = model.rx {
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
                    if phoneOpen {
                        PhoneView(model: model.phone).frame(minHeight: 210)
                    }
                    if eqOpen {
                        EqView(model: model.eq).frame(minHeight: 210)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(width: 311)
    }
}

// MARK: - Side model

@MainActor @Observable
final class SideModel: NSObject {
    let tx = TxModel()
    let cw = CWModel()
    let pcw = PCWModel()
    let phone = PhoneModel()
    let eq = EqModel()
    private(set) var rx: RxModel?
    private(set) var meters = SideMeters()
    private var radio: Radio?
    private var split = ReceiverSplit()

    override init() {
        super.init()
        NCtr.makeObserver(self, with: #selector(added), of: .radioHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(removed), of: .radioWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(sliceChanged), of: .sliceHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(sliceChanged), of: .sliceBecameActive)
        NCtr.makeObserver(self, with: #selector(sliceRemoved), of: .sliceWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(profileAdded), of: .profileHasBeenAdded)
        NCtr.makeObserver(self, with: #selector(profileRemoved), of: .profileWillBeRemoved)
        NCtr.makeObserver(self, with: #selector(meterUpdated), of: .txMeterUpdated)
        NCtr.makeObserver(self, with: #selector(meterUpdated), of: .pcwMeterUpdated)
        NCtr.makeObserver(self, with: #selector(meterUpdated), of: .cwMeterUpdated)
        NCtr.makeObserver(self, with: #selector(meterUpdated), of: .sliceMeterUpdated)
        connect(Api.sharedInstance.radio)
    }

    func connect(_ radio: Radio?) {
        if self.radio !== radio {
            split = ReceiverSplit()
            rx = nil
        }
        self.radio = radio
        meters = SideMeters()
        tx.connect(radio)
        pcw.connect(radio)
        eq.connect(radio)
        phone.connect(radio?.transmit)
        cw.connect(radio?.transmit)
        select(radio?.findActiveSlice())
    }

    private func select(_ slice: xLib6000.Slice?) {
        guard rx?.slice !== slice else { return }
        meters.signal.value = -127
        if let radio, let slice {
            rx = RxModel(slice: slice, radio: radio, split: split)
        } else {
            rx = nil
        }
    }

    @objc private func added(_ note: Notification) {
        guard let radio = note.object as? Radio else { return }
        DispatchQueue.main.async { [weak self] in self?.connect(radio) }
    }

    @objc private func removed(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in self?.connect(nil) }
    }

    @objc private func sliceChanged(_ note: Notification) {
        guard let slice = note.object as? xLib6000.Slice else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let radio, radio.slices[slice.id] === slice else { return }
            select(slice.active ? slice : radio.findActiveSlice())
        }
    }

    @objc private func sliceRemoved(_ note: Notification) {
        guard let slice = note.object as? xLib6000.Slice else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            split.removed(slice)
            if rx?.slice === slice {
                let active = radio?.findActiveSlice()
                select(active === slice ? nil : active)
            }
        }
    }

    @objc private func profileAdded(_ note: Notification) {
        guard let profile = note.object as? Profile else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, radio?.profiles[profile.id] === profile else { return }
            if profile.id == Profile.Group.tx.rawValue { tx.observeProfile(profile) }
            if profile.id == Profile.Group.mic.rawValue { pcw.observeProfile(profile) }
        }
    }

    @objc private func profileRemoved(_ note: Notification) {
        guard let profile = note.object as? Profile else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if tx.profile === profile { tx.observeProfile(nil) }
            if pcw.profile === profile { pcw.observeProfile(nil) }
        }
    }

    @objc private func meterUpdated(_ note: Notification) {
        guard let meter = note.object as? Meter, let current = Api.sharedInstance.radio else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, radio === current else { return }
            meters.update(meter, radio: current, slice: rx?.slice)
        }
    }
}
