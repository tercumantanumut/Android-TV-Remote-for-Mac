import Foundation
import Security

struct RemoteIdentity {
    let certificateDERURL: URL
    let pkcs12URL: URL
}

enum RemoteIdentityStoreError: LocalizedError {
    case opensslUnavailable
    case generationFailed(String)
    case invalidIdentityArchive

    var errorDescription: String? {
        switch self {
        case .opensslUnavailable:
            return "OpenSSL is not available on this Mac, so the remote identity could not be generated."
        case .generationFailed(let details):
            return details.isEmpty ? "The local remote identity could not be generated." : details
        case .invalidIdentityArchive:
            return "The generated client identity archive could not be read."
        }
    }
}

final class RemoteIdentityStore {
    static let shared = RemoteIdentityStore()

    private let password = "androidtvremote"
    private let fileManager = FileManager.default

    private lazy var directoryURL: URL = {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return appSupport
            .appendingPathComponent("AndroidTVRemote", isDirectory: true)
            .appendingPathComponent("Identity", isDirectory: true)
    }()

    private var privateKeyURL: URL { directoryURL.appendingPathComponent("client-key.pem") }
    private var certificatePEMURL: URL { directoryURL.appendingPathComponent("client-cert.pem") }
    private var certificateDERURL: URL { directoryURL.appendingPathComponent("client-cert.der") }
    private var pkcs12URL: URL { directoryURL.appendingPathComponent("client-identity.p12") }

    private init() {}

    func prepareIdentity() throws -> RemoteIdentity {
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        guard fileManager.fileExists(atPath: "/usr/bin/openssl") else {
            throw RemoteIdentityStoreError.opensslUnavailable
        }

        if !fileManager.fileExists(atPath: pkcs12URL.path) || !fileManager.fileExists(atPath: certificateDERURL.path) {
            try generateIdentityIfNeeded()
        }

        return RemoteIdentity(certificateDERURL: certificateDERURL, pkcs12URL: pkcs12URL)
    }

    func loadIdentity() throws -> SecIdentity {
        let identity = try prepareIdentity()
        let archive = try Data(contentsOf: identity.pkcs12URL)
        let importOptions = [kSecImportExportPassphrase as String: password] as NSDictionary
        var importedItems: CFArray?
        let status = SecPKCS12Import(archive as NSData, importOptions, &importedItems)

        guard status == errSecSuccess,
              let items = importedItems as? [[String: Any]],
              let firstItem = items.first,
              let secIdentityAny = firstItem[kSecImportItemIdentity as String] else {
            throw RemoteIdentityStoreError.invalidIdentityArchive
        }

        return secIdentityAny as! SecIdentity
    }

    func clientCertificateData() throws -> Data {
        let identity = try prepareIdentity()
        return try Data(contentsOf: identity.certificateDERURL)
    }

    private func generateIdentityIfNeeded() throws {
        let commonName = Host.current().localizedName ?? "AndroidTVRemote Mac"
        let subject = "/CN=\(commonName.replacingOccurrences(of: "/", with: "-"))/O=AndroidTVRemote"

        try runOpenSSL(arguments: [
            "req",
            "-x509",
            "-newkey", "rsa:2048",
            "-keyout", privateKeyURL.path,
            "-out", certificatePEMURL.path,
            "-days", "3650",
            "-nodes",
            "-sha256",
            "-subj", subject
        ])

        try runOpenSSL(arguments: [
            "x509",
            "-in", certificatePEMURL.path,
            "-outform", "der",
            "-out", certificateDERURL.path
        ])

        try runOpenSSL(arguments: [
            "pkcs12",
            "-export",
            "-inkey", privateKeyURL.path,
            "-in", certificatePEMURL.path,
            "-out", pkcs12URL.path,
            "-passout", "pass:\(password)"
        ])
    }

    private func runOpenSSL(arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        process.arguments = arguments

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let stdout = String(data: outputPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            let stderr = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw RemoteIdentityStoreError.generationFailed([stdout, stderr]
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}
