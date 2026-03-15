import Combine
import Darwin
import Foundation

@MainActor
final class DeviceDiscoveryService: NSObject, ObservableObject {
    static let shared = DeviceDiscoveryService()

    @Published private(set) var devices: [RemoteDevice] = []
    @Published private(set) var isSearching = false

    private let browserV1 = NetServiceBrowser()
    private let browserV2 = NetServiceBrowser()
    private let serviceTypes = ["_androidtvremote._tcp.", "_androidtvremote2._tcp."]

    private var services: [NetService] = []
    private var pendingResolutions: Set<ObjectIdentifier> = []
    private var activeBrowsers: Set<ObjectIdentifier> = []

    override init() {
        super.init()
        browserV1.delegate = self
        browserV2.delegate = self
    }

    func startBrowsing() {
        resetDiscovery(clearDevices: true)
        isSearching = true

        browserV1.searchForServices(ofType: serviceTypes[0], inDomain: "local.")
        browserV2.searchForServices(ofType: serviceTypes[1], inDomain: "local.")
    }

    func stopBrowsing() {
        browserV1.stop()
        browserV2.stop()
        isSearching = false
        activeBrowsers.removeAll()
        services.forEach { $0.stop() }
        pendingResolutions.removeAll()
    }

    private func resetDiscovery(clearDevices: Bool) {
        browserV1.stop()
        browserV2.stop()
        activeBrowsers.removeAll()
        services.forEach { $0.stop() }
        services.removeAll()
        pendingResolutions.removeAll()

        if clearDevices {
            devices.removeAll()
        }
    }

    private func add(service: NetService) {
        guard !services.contains(where: { $0.name == service.name && $0.domain == service.domain && $0.type == service.type }) else {
            return
        }

        service.delegate = self
        services.append(service)
        pendingResolutions.insert(ObjectIdentifier(service))
        service.resolve(withTimeout: 8)
    }

    private func remove(service: NetService) {
        services.removeAll { $0.name == service.name && $0.domain == service.domain && $0.type == service.type }
        pendingResolutions.remove(ObjectIdentifier(service))
        devices.removeAll { $0.name == service.name && $0.serviceType == service.type }
    }

    private func upsertResolvedService(_ service: NetService) {
        pendingResolutions.remove(ObjectIdentifier(service))

        let host: String
        if let numericHost = hostFromAddresses(service.addresses), !numericHost.isEmpty {
            host = numericHost
        } else if let hostname = service.hostName?.trimmingCharacters(in: CharacterSet(charactersIn: ".")), !hostname.isEmpty {
            host = hostname
        } else {
            host = service.name
        }

        let device = RemoteDevice(name: service.name, host: host, domain: service.domain, serviceType: service.type)
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            devices[index] = device
        } else {
            devices.append(device)
            devices.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }

        isSearching = !pendingResolutions.isEmpty || !activeBrowsers.isEmpty
    }

    private func hostFromAddresses(_ addresses: [Data]?) -> String? {
        guard let addresses else {
            return nil
        }

        for address in addresses {
            let host = address.withUnsafeBytes { rawBuffer -> String? in
                guard let baseAddress = rawBuffer.baseAddress else {
                    return nil
                }

                let socketAddress = baseAddress.assumingMemoryBound(to: sockaddr.self)
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))

                let result = getnameinfo(
                    socketAddress,
                    socklen_t(socketAddress.pointee.sa_len),
                    &hostBuffer,
                    socklen_t(hostBuffer.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )

                guard result == 0 else {
                    return nil
                }

                let rawHost = String(cString: hostBuffer)
                return rawHost.split(separator: "%", maxSplits: 1).first.map(String.init)
            }

            if let host, !host.isEmpty {
                return host
            }
        }

        return nil
    }
}

extension DeviceDiscoveryService: NetServiceBrowserDelegate {
    func netServiceBrowserWillSearch(_ browser: NetServiceBrowser) {
        activeBrowsers.insert(ObjectIdentifier(browser))
        isSearching = true
    }

    func netServiceBrowserDidStopSearch(_ browser: NetServiceBrowser) {
        activeBrowsers.remove(ObjectIdentifier(browser))
        isSearching = !pendingResolutions.isEmpty || !activeBrowsers.isEmpty
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        add(service: service)
        if !moreComing {
            isSearching = !pendingResolutions.isEmpty || !activeBrowsers.isEmpty
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        remove(service: service)
        if !moreComing {
            isSearching = !pendingResolutions.isEmpty || !activeBrowsers.isEmpty
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) {
        activeBrowsers.remove(ObjectIdentifier(browser))
        isSearching = !pendingResolutions.isEmpty || !activeBrowsers.isEmpty
    }
}

extension DeviceDiscoveryService: NetServiceDelegate {
    func netServiceDidResolveAddress(_ sender: NetService) {
        upsertResolvedService(sender)
        isSearching = !pendingResolutions.isEmpty || !activeBrowsers.isEmpty
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String : NSNumber]) {
        pendingResolutions.remove(ObjectIdentifier(sender))
        isSearching = !pendingResolutions.isEmpty || !activeBrowsers.isEmpty
    }
}
