import AppKit
import SwiftyUserDefaults

/// A persisted name and its fallback, shared by native and legacy preference readers.
struct Preference<Value> {
    let key: String
    let defaultValue: Value

    init(_ key: String, _ defaultValue: Value) {
        self.key = key
        self.defaultValue = defaultValue
    }
}

extension UserDefaults {
    /// Reads and writes property-list preferences using their declared types and fallbacks.
    subscript<Value>(_ preference: Preference<Value>) -> Value {
        get { object(forKey: preference.key) as? Value ?? preference.defaultValue }
        set { set(newValue, forKey: preference.key) }
    }

    /// Existing colors are keyed archives. Restrict decoding to NSColor and its subclasses.
    subscript(_ preference: Preference<NSColor>) -> NSColor {
        get {
            guard let data = data(forKey: preference.key),
                  let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data)
            else { return preference.defaultValue }
            return color
        }
        set {
            guard let data = try? NSKeyedArchiver.archivedData(withRootObject: newValue, requiringSecureCoding: true)
            else { return }
            set(data, forKey: preference.key)
        }
    }

    /// Clearing a saved radio or account removes the key from the persistent domain.
    subscript(_ preference: Preference<String?>) -> String? {
        get { string(forKey: preference.key) ?? preference.defaultValue }
        set {
            if let newValue {
                set(newValue, forKey: preference.key)
            } else {
                removeObject(forKey: preference.key)
            }
        }
    }
}

/// Observes only the requested defaults keys. Release the token to stop observing.
/// KVO delivers changes on the writer's thread, so UI work must hop to the main actor.
final class PreferenceObservation: NSObject {
    private let store: UserDefaults
    private let keys: Set<String>
    private let onChange: () -> Void

    init(_ keys: [String], store: UserDefaults = .standard, onChange: @escaping () -> Void) {
        self.store = store
        self.keys = Set(keys)
        self.onChange = onChange
        super.init()
        for key in self.keys {
            store.addObserver(self, forKeyPath: key, options: [], context: nil)
        }
    }

    deinit {
        for key in keys {
            store.removeObserver(self, forKeyPath: key)
        }
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        guard let keyPath, keys.contains(keyPath) else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
            return
        }
        onChange()
    }
}

enum AppPreferences {
    static let cwxViewOpen = Preference("cwxViewOpen", false)
    static let clientId = Preference<String?>("clientId", nil)
    static let defaultRadio = Preference<String?>("defaultRadio", nil)
    static let eqRxSelected = Preference("eqRxSelected", false)
    static let flagBorderEnabled = Preference("flagBorderEnabled", false)
    static let logLevel = Preference("logLevel", "Debug")
    static let macAudioActive = Preference("macAudioActive", false)
    static let markersEnabled = Preference("markersEnabled", false)
    static let preferencesTabId = Preference("preferencesTabId", "radio")
    static let profileType = Preference("profileType", "global")
    static let quickMode0 = Preference("quickMode0", "usb")
    static let quickMode1 = Preference("quickMode1", "lsb")
    static let quickMode2 = Preference("quickMode2", "cw")
    static let quickMode3 = Preference("quickMode3", "am")
    static let sideViewOpen = Preference("sideViewOpen", false)
    static let sideRxOpen = Preference("sideRxOpen", false)
    static let sideTxOpen = Preference("sideTxOpen", false)
    static let sidePcwOpen = Preference("sidePcwOpen", false)
    static let sidePhneOpen = Preference("sidePhneOpen", false)
    static let sideEqOpen = Preference("sideEqOpen", false)
    static let smartLinkEnabled = Preference("smartLinkEnabled", true)
    static let smartLinkWasLoggedIn = Preference("smartLinkWasLoggedIn", false)
    static let splitDistance = Preference("splitDistance", 5_000)
    static let supportingApps = Preference<[[String: Any]]>("supportingApps", [])
    static let showStartupMessage = Preference("showStartupMessage", true)
    static let tnfsEnabled = Preference("tnfsEnabled", false)
    static let spectrumFillLevel = Preference("spectrumFillLevel", 0)
    static let userEmail = Preference<String?>("userEmail", nil)

    // Panafall colors
    static let dbLegend = Preference("dbLegend", NSColor(red: 0.0, green: 1.0, blue: 0.0, alpha: 1.0))
    static let frequencyLegend = Preference("frequencyLegend", NSColor(red: 0.0, green: 1.0, blue: 0.0, alpha: 1.0))
    static let gridLine = Preference("gridLine", NSColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 0.3))
    static let marker = Preference("marker", NSColor(red: 1.0, green: 1.0, blue: 0.0, alpha: 1.0))
    static let markerEdge = Preference("markerEdge", NSColor(red: 1.0, green: 0.0, blue: 0.0, alpha: 0.2))
    static let markerSegment = Preference("markerSegment", NSColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.2))
    static let sliceActive = Preference("sliceActive", NSColor(red: 1.0, green: 0.0, blue: 0.0, alpha: 0.6))
    static let sliceFilter = Preference("sliceFilter", NSColor(red: 0.3, green: 0.3, blue: 0.3, alpha: 0.3))
    static let sliceInactive = Preference("sliceInactive", NSColor(red: 1.0, green: 1.0, blue: 0.0, alpha: 0.6))
    static let spectrum = Preference("spectrum", NSColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
    static let spectrumBackground = Preference("spectrumBackground", NSColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0))
    static let tnfActive = Preference("tnfActive", NSColor(red: 0.0, green: 0.5, blue: 0.0, alpha: 0.2))
    static let tnfInactive = Preference("tnfInactive", NSColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 0.2))

    // Display settings
    static let dbLegendSpacing = Preference("dbLegendSpacing", "10")
    static let dbLegendSpacings = Preference("dbLegendSpacings", ["5", "10", "15", "20"])
    static let timeLegendSpacing = Preference("timeLegendSpacing", "5")
    static let timeLegendSpacings = Preference("timeLegendSpacings", ["5", "10", "20", "30", "60"])
    static let panadapterEnabled = Preference("panadapterEnabled", true)
    static let waterfallEnabled = Preference("waterfallEnabled", true)

    /// Register fallback values without writing over saved preferences.
    /// Optional strings remain absent and colors fall back to their declared values.
    static func registerDefaults(in store: UserDefaults = .standard) {
        store.register(defaults: [
            cwxViewOpen.key: cwxViewOpen.defaultValue,
            eqRxSelected.key: eqRxSelected.defaultValue,
            flagBorderEnabled.key: flagBorderEnabled.defaultValue,
            logLevel.key: logLevel.defaultValue,
            macAudioActive.key: macAudioActive.defaultValue,
            markersEnabled.key: markersEnabled.defaultValue,
            preferencesTabId.key: preferencesTabId.defaultValue,
            profileType.key: profileType.defaultValue,
            quickMode0.key: quickMode0.defaultValue,
            quickMode1.key: quickMode1.defaultValue,
            quickMode2.key: quickMode2.defaultValue,
            quickMode3.key: quickMode3.defaultValue,
            sideViewOpen.key: sideViewOpen.defaultValue,
            sideRxOpen.key: sideRxOpen.defaultValue,
            sideTxOpen.key: sideTxOpen.defaultValue,
            sidePcwOpen.key: sidePcwOpen.defaultValue,
            sidePhneOpen.key: sidePhneOpen.defaultValue,
            sideEqOpen.key: sideEqOpen.defaultValue,
            smartLinkEnabled.key: smartLinkEnabled.defaultValue,
            smartLinkWasLoggedIn.key: smartLinkWasLoggedIn.defaultValue,
            splitDistance.key: splitDistance.defaultValue,
            supportingApps.key: supportingApps.defaultValue,
            showStartupMessage.key: showStartupMessage.defaultValue,
            tnfsEnabled.key: tnfsEnabled.defaultValue,
            spectrumFillLevel.key: spectrumFillLevel.defaultValue,
            dbLegendSpacing.key: dbLegendSpacing.defaultValue,
            dbLegendSpacings.key: dbLegendSpacings.defaultValue,
            timeLegendSpacing.key: timeLegendSpacing.defaultValue,
            timeLegendSpacings.key: timeLegendSpacings.defaultValue,
            panadapterEnabled.key: panadapterEnabled.defaultValue,
            waterfallEnabled.key: waterfallEnabled.defaultValue
        ])
    }
}

// MARK: - SwiftyUserDefaults compatibility

extension NSColor: @retroactive DefaultsSerializable {}

private extension Preference where Value: DefaultsSerializable, Value.Bridge.T == Value {
    var legacyKey: DefaultsKey<Value> {
        DefaultsKey(key, defaultValue: defaultValue)
    }
}

extension DefaultsKeys {
    var cwxViewOpen: DefaultsKey<Bool> { AppPreferences.cwxViewOpen.legacyKey }
    var clientId: DefaultsKey<String?> { .init(AppPreferences.clientId.key) }
    var defaultRadio: DefaultsKey<String?> { .init(AppPreferences.defaultRadio.key) }
    var eqRxSelected: DefaultsKey<Bool> { AppPreferences.eqRxSelected.legacyKey }
    var flagBorderEnabled: DefaultsKey<Bool> { AppPreferences.flagBorderEnabled.legacyKey }
    var logLevel: DefaultsKey<String> { AppPreferences.logLevel.legacyKey }
    var macAudioActive: DefaultsKey<Bool> { AppPreferences.macAudioActive.legacyKey }
    var markersEnabled: DefaultsKey<Bool> { AppPreferences.markersEnabled.legacyKey }
    var preferencesTabId: DefaultsKey<String> { AppPreferences.preferencesTabId.legacyKey }
    var profileType: DefaultsKey<String> { AppPreferences.profileType.legacyKey }
    var quickMode0: DefaultsKey<String> { AppPreferences.quickMode0.legacyKey }
    var quickMode1: DefaultsKey<String> { AppPreferences.quickMode1.legacyKey }
    var quickMode2: DefaultsKey<String> { AppPreferences.quickMode2.legacyKey }
    var quickMode3: DefaultsKey<String> { AppPreferences.quickMode3.legacyKey }
    var sideViewOpen: DefaultsKey<Bool> { AppPreferences.sideViewOpen.legacyKey }
    var sideRxOpen: DefaultsKey<Bool> { AppPreferences.sideRxOpen.legacyKey }
    var sideTxOpen: DefaultsKey<Bool> { AppPreferences.sideTxOpen.legacyKey }
    var sidePcwOpen: DefaultsKey<Bool> { AppPreferences.sidePcwOpen.legacyKey }
    var sidePhneOpen: DefaultsKey<Bool> { AppPreferences.sidePhneOpen.legacyKey }
    var sideEqOpen: DefaultsKey<Bool> { AppPreferences.sideEqOpen.legacyKey }
    var smartLinkEnabled: DefaultsKey<Bool> { AppPreferences.smartLinkEnabled.legacyKey }
    var smartLinkWasLoggedIn: DefaultsKey<Bool> { AppPreferences.smartLinkWasLoggedIn.legacyKey }
    var splitDistance: DefaultsKey<Int> { AppPreferences.splitDistance.legacyKey }
    var supportingApps: DefaultsKey<[[String: Any]]> { AppPreferences.supportingApps.legacyKey }
    var showStartupMessage: DefaultsKey<Bool> { AppPreferences.showStartupMessage.legacyKey }
    var tnfsEnabled: DefaultsKey<Bool> { AppPreferences.tnfsEnabled.legacyKey }
    var spectrumFillLevel: DefaultsKey<Int> { AppPreferences.spectrumFillLevel.legacyKey }
    var userEmail: DefaultsKey<String?> { .init(AppPreferences.userEmail.key) }
    var dbLegend: DefaultsKey<NSColor> { AppPreferences.dbLegend.legacyKey }
    var frequencyLegend: DefaultsKey<NSColor> { AppPreferences.frequencyLegend.legacyKey }
    var gridLine: DefaultsKey<NSColor> { AppPreferences.gridLine.legacyKey }
    var marker: DefaultsKey<NSColor> { AppPreferences.marker.legacyKey }
    var markerEdge: DefaultsKey<NSColor> { AppPreferences.markerEdge.legacyKey }
    var markerSegment: DefaultsKey<NSColor> { AppPreferences.markerSegment.legacyKey }
    var sliceActive: DefaultsKey<NSColor> { AppPreferences.sliceActive.legacyKey }
    var sliceFilter: DefaultsKey<NSColor> { AppPreferences.sliceFilter.legacyKey }
    var sliceInactive: DefaultsKey<NSColor> { AppPreferences.sliceInactive.legacyKey }
    var spectrum: DefaultsKey<NSColor> { AppPreferences.spectrum.legacyKey }
    var spectrumBackground: DefaultsKey<NSColor> { AppPreferences.spectrumBackground.legacyKey }
    var tnfActive: DefaultsKey<NSColor> { AppPreferences.tnfActive.legacyKey }
    var tnfInactive: DefaultsKey<NSColor> { AppPreferences.tnfInactive.legacyKey }
    var dbLegendSpacing: DefaultsKey<String> { AppPreferences.dbLegendSpacing.legacyKey }
    var dbLegendSpacings: DefaultsKey<[String]> { AppPreferences.dbLegendSpacings.legacyKey }
    var timeLegendSpacing: DefaultsKey<String> { AppPreferences.timeLegendSpacing.legacyKey }
    var timeLegendSpacings: DefaultsKey<[String]> { AppPreferences.timeLegendSpacings.legacyKey }
    var panadapterEnabled: DefaultsKey<Bool> { AppPreferences.panadapterEnabled.legacyKey }
    var waterfallEnabled: DefaultsKey<Bool> { AppPreferences.waterfallEnabled.legacyKey }
}
