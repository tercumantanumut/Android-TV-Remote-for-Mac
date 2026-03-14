import Foundation

final class PairedDeviceStore {
    private let defaults = UserDefaults.standard
    private let key = "pairedDevice.v1"

    func saveLastDevice(_ device: RemoteDevice) {
        do {
            let data = try JSONEncoder().encode(device)
            defaults.set(data, forKey: key)
        } catch {
            defaults.removeObject(forKey: key)
        }
    }

    func loadLastDevice() -> RemoteDevice? {
        guard let data = defaults.data(forKey: key) else {
            return nil
        }

        return try? JSONDecoder().decode(RemoteDevice.self, from: data)
    }
}
