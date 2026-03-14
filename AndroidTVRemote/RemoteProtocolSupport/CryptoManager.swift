//
//  CryptoManager.swift
//
//
//  Created by Roman Odyshew on 15.10.2023.
//

import Foundation
import CryptoKit

public class CryptoManager {
    public var clientPublicCertificate: (() -> Result<SecKey>)?
    public var serverPublicCertificate: (() -> Result<SecKey>)?

    public init() {}

    func getEncodedCert(_ code: String) -> Result<[UInt8]> {
        if code.count != 6 {
            return .Error(.invalidCode(description: "The code should contain 6 characters"))
        }

        guard let firstNumber = UInt8(String(code.prefix(2)), radix: 16),
              let secondNumber = UInt8(String(code.dropFirst(2).prefix(2)), radix: 16),
              let thirdNumber = UInt8(String(code.suffix(2)), radix: 16)
        else {
            return .Error(.invalidCode(description: "The code should contain only hex characters"))
        }

        let codeBytes: [UInt8] = [secondNumber, thirdNumber]

        let clientComponents: (mod: Data, exp: Data)
        let serverComponents: (mod: Data, exp: Data)

        guard let clientCert = clientPublicCertificate?() else {
            return .Error(.noClientPublicCertificate)
        }

        guard let serverCert = serverPublicCertificate?() else {
            return .Error(.noServerPublicCertificate)
        }

        switch clientCert {
        case .Result(let secKey):
            switch getCertComponents(secKey) {
            case .Result(let data):
                clientComponents = data
            case .Error(let error):
                return .Error(error)
            }
        case .Error(let error):
            return .Error(error)
        }

        switch serverCert {
        case .Result(let secKey):
            switch getCertComponents(secKey) {
            case .Result(let data):
                serverComponents = data
            case .Error(let error):
                return .Error(error)
            }
        case .Error(let error):
            return .Error(error)
        }

        var shaHash = CryptoKit.SHA256()
        shaHash.update(data: clientComponents.mod)
        shaHash.update(data: clientComponents.exp)
        shaHash.update(data: serverComponents.mod)
        shaHash.update(data: serverComponents.exp)
        shaHash.update(data: Data(codeBytes))

        let hashData: [UInt8] = shaHash.finalize().map { $0 }

        guard hashData.first == firstNumber else {
            return .Error(.wrongCode)
        }

        return .Result(hashData)
    }

    private func getCertComponents(_ secKey: SecKey) -> Result<(mod: Data, exp: Data)> {
        let publicKeyData: Data

        switch getPublicCertData(secKey) {
        case .Result(let data):
            publicKeyData = data
        case .Error(let error):
            return .Error(error)
        }

        guard let components = parseRSAPublicKey(publicKeyData) else {
            return .Error(.invalidCertData)
        }

        return .Result((mod: components.modulus, exp: components.exponent))
    }

    private func getPublicCertData(_ publicKey: SecKey) -> Result<Data> {
        guard let publicKeyAttributes = SecKeyCopyAttributes(publicKey) as? [String: Any] else {
            return .Error(.noSecAttributes)
        }

        guard let keyType = publicKeyAttributes[kSecAttrKeyType as String] as? String,
              keyType == (kSecAttrKeyTypeRSA as String) else {
            return .Error(.notRSAKey)
        }

        guard let keyClass = publicKeyAttributes[kSecAttrKeyClass as String] as? String,
              keyClass == (kSecAttrKeyClassPublic as String) else {
            return .Error(.notPublicKey)
        }

        var exportError: Unmanaged<CFError>?
        guard let externalRepresentation = SecKeyCopyExternalRepresentation(publicKey, &exportError) as Data? else {
            return .Error(.noValueData)
        }

        if externalRepresentation.count < 8 {
            return .Error(.invalidCertData)
        }

        return .Result(externalRepresentation)
    }

    private func parseRSAPublicKey(_ data: Data) -> (modulus: Data, exponent: Data)? {
        var index = 0

        guard index < data.count, data[index] == 0x30 else {
            return nil
        }
        index += 1

        guard let sequenceLength = readASN1Length(data, &index), index + sequenceLength <= data.count else {
            return nil
        }

        guard let modulus = readASN1Integer(data, &index) else {
            return nil
        }

        guard let exponent = readASN1Integer(data, &index) else {
            return nil
        }

        let cleanedModulus = modulus.first == 0x00 ? modulus.dropFirst() : modulus[...]
        let cleanedExponent = exponent.first == 0x00 ? exponent.dropFirst() : exponent[...]

        guard !cleanedModulus.isEmpty, !cleanedExponent.isEmpty else {
            return nil
        }

        return (Data(cleanedModulus), Data(cleanedExponent))
    }

    private func readASN1Length(_ data: Data, _ index: inout Int) -> Int? {
        guard index < data.count else {
            return nil
        }

        let first = Int(data[index])
        index += 1

        if first & 0x80 == 0 {
            return first
        }

        let byteCount = first & 0x7F
        guard byteCount > 0, byteCount <= 4, index + byteCount <= data.count else {
            return nil
        }

        var length = 0
        for _ in 0..<byteCount {
            length = (length << 8) | Int(data[index])
            index += 1
        }

        return length
    }

    private func readASN1Integer(_ data: Data, _ index: inout Int) -> Data? {
        guard index < data.count, data[index] == 0x02 else {
            return nil
        }
        index += 1

        guard let length = readASN1Length(data, &index),
              length > 0,
              index + length <= data.count else {
            return nil
        }

        let integerData = data.subdata(in: index..<(index + length))
        index += length

        return integerData
    }
}
