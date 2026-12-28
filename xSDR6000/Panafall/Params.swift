import xLib6000

typealias LogFunction = (String, MessageLevel, StaticString, StaticString, Int) -> Void

public struct Params: Identifiable {
    public struct ID: Hashable {
        fileprivate let panadapter: ObjectIdentifier
        fileprivate let waterfall: ObjectIdentifier
    }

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
    public var id: ID {
        ID(panadapter: ObjectIdentifier(panadapter), waterfall: ObjectIdentifier(waterfall))
    }
}
