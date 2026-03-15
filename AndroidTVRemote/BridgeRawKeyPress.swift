import Foundation

struct RawKeyPress: RequestDataProtocol {
    let keyCode: UInt
    let direction: Direction

    var data: Data {
        let encodedKey = Encoder.encodeVarint(keyCode)
        var payload = Data()
        payload.append(contentsOf: [0x52, UInt8(3 + encodedKey.count), 0x08])
        payload.append(contentsOf: encodedKey)
        payload.append(contentsOf: [0x10, direction.rawValue])
        return payload
    }
}
