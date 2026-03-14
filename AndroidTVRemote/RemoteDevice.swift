import Foundation

struct RemoteDevice: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let host: String
    let domain: String
    let serviceType: String

    init(name: String, host: String, domain: String = "local.", serviceType: String = "_androidtvremote._tcp.") {
        let normalizedHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        self.id = "\(name.lowercased())@\(normalizedHost.lowercased())"
        self.name = name
        self.host = normalizedHost
        self.domain = domain
        self.serviceType = serviceType
    }

    var subtitle: String {
        host
    }
}
