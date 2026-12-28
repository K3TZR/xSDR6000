import xLib6000

typealias LogFunction = (String, MessageLevel, StaticString, StaticString, Int) -> Void

public struct Params {
    let api: Api
    let log: LogFunction
    let radio: Radio
    let panadapter: Panadapter
    let waterfall: Waterfall

    var center: Int { panadapter.center }
    var bandwidth: Int { panadapter.bandwidth }
    var start: Int { center - bandwidth / 2 }
    var end: Int { center + bandwidth / 2 }

    // Stream IDs can be reused by a new connection.
    func matches(_ other: Params) -> Bool {
        panadapter === other.panadapter && waterfall === other.waterfall
    }
}
