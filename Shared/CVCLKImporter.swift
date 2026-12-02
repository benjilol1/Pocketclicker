import Foundation
import CryptoKit
import zlib

public enum CVCLKImportError: LocalizedError {
    case unreadableFile
    case invalidCVCLK(String)
    case missingRequiredLayers(String)
    case invalidFolder

    public var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Could not read that file. Make sure it is downloaded locally in the Files app."
        case .invalidCVCLK(let reason):
            return "Could not unpack .cvclk file: \(reason)"
        case .missingRequiredLayers(let detail):
            return "Character is missing required layers: \(detail)"
        case .invalidFolder:
            return "Could not access that folder."
        }
    }
}

public struct CVCLKImportResult: Sendable {
    public let characterIds: [String]
    public let characterNames: [String]
    public let importedLayerCount: Int
    public let lineCount: Int
}

public enum CVCLKImporter {
    public static let imageSlots = [
        "back1", "back2", "head1", "head2", "head3", "head4", "head5",
        "body", "body2", "side1", "side2",
        "ex1", "ex1p", "ex2", "ex2p", "ex3", "ex3p", "ex4", "ex4p"
    ]

    private static let bcvclk2Magic = Data("BCVCLK2\n".utf8)
    private static let transportKeyHex = "73ca62079026ebb61663058e0d16e32be688bc36a8677299b75251a27d6ea2ba"

    /// Unpacks native BUG Clicker BCVCLK2 (.cvclk) or plain JSON directly into native BUG Clicker format!
    public static func importCVCLK(from fileURL: URL, into charactersRoot: URL) throws -> CVCLKImportResult {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }

        guard let rawData = try? Data(contentsOf: fileURL), !rawData.isEmpty else {
            throw CVCLKImportError.unreadableFile
        }

        let jsonData = rawData.starts(with: bcvclk2Magic) ? try unpackBCVCLK2(rawData) : rawData
        guard let rootObj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw CVCLKImportError.invalidCVCLK("Unpacked content was not valid JSON.")
        }

        let charDicts: [[String: Any]]
        if let arr = rootObj["characters"] as? [[String: Any]], !arr.isEmpty {
            charDicts = arr
        } else {
            charDicts = [rootObj]
        }

        var importedIds: [String] = []
        var importedNames: [String] = []
        var totalLayers = 0
        var totalLines = 0

        for ch in charDicts {
            let rawName = (ch["name"] as? String) ?? (ch["id"] as? String) ?? fileURL.deletingPathExtension().lastPathComponent
            let cleanName = rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Imported" : rawName
            let charId = sanitizeId(cleanName)
            let destDir = charactersRoot.appendingPathComponent(charId, isDirectory: true)
            try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

            var nativeChar = ch
            for stripKey in ["images", "imageUrls", "petImages", "bubbleImages", "sound", "soundMore", "lineSoundFiles", "parts", "font"] {
                nativeChar.removeValue(forKey: stripKey)
            }
            nativeChar["id"] = charId

            var savedLayers = 0
            if let images = ch["images"] as? [String: Any] {
                for slot in imageSlots {
                    if let durl = images[slot] as? String, let imgData = decodeBase64Data(durl) {
                        let fname = "\(slot).png"
                        try imgData.write(to: destDir.appendingPathComponent(fname))
                        nativeChar[slot] = fname
                        savedLayers += 1
                    }
                }
            }

            if let petImages = ch["petImages"] as? [String: Any] {
                for (k, v) in petImages {
                    if let durl = v as? String, let imgData = decodeBase64Data(durl) {
                        let fname = "petImg\(k).png"
                        try? imgData.write(to: destDir.appendingPathComponent(fname))
                        nativeChar["petImg\(k)"] = fname
                    }
                }
            }

            if let snd = ch["sound"] as? String, let sData = decodeBase64Data(snd) {
                let ext = audioExtFromDataURL(snd)
                let fname = "sound.\(ext)"
                try? sData.write(to: destDir.appendingPathComponent(fname))
                nativeChar["soundFile"] = fname
            }

            if let lsFiles = ch["lineSoundFiles"] as? [String: Any] {
                for (fname, v) in lsFiles {
                    if let durl = v as? String, let sData = decodeBase64Data(durl) {
                        try? sData.write(to: destDir.appendingPathComponent(fname))
                    }
                }
            }

            var rigArr: [[String: Any]] = []
            if let parts = ch["parts"] as? [[String: Any]] {
                for (idx, part) in parts.enumerated() {
                    guard let slot = part["slot"] as? String,
                          let imgStr = part["image"] as? String,
                          let imgData = decodeBase64Data(imgStr) else { continue }
                    let rid = (part["rigId"] as? String) ?? "r\(idx + 1)"
                    let fname = "rig_\(rid).png"
                    try? imgData.write(to: destDir.appendingPathComponent(fname))
                    rigArr.append([
                        "id": rid,
                        "kind": slot,
                        "on": (part["on"] as? Bool) ?? true,
                        "img": fname,
                        "prot": false,
                        "locked": false,
                        "s": (part["settings"] as? [String: Any]) ?? [:]
                    ])
                }
            }
            nativeChar["rig"] = rigArr

            guard savedLayers > 0 else { continue }
            let encoded = try JSONSerialization.data(withJSONObject: nativeChar, options: [.prettyPrinted])
            try encoded.write(to: destDir.appendingPathComponent("character.json"))

            importedIds.append(charId)
            importedNames.append(cleanName)
            totalLayers += savedLayers
            totalLines += ((ch["lines"] as? [String])?.count ?? 0) + ((ch["idleLines"] as? [String])?.count ?? 0)
        }

        guard !importedIds.isEmpty else {
            throw CVCLKImportError.missingRequiredLayers("No valid characters found in .cvclk bundle.")
        }

        return CVCLKImportResult(
            characterIds: importedIds,
            characterNames: importedNames,
            importedLayerCount: totalLayers,
            lineCount: totalLines
        )
    }

    private static func unpackBCVCLK2(_ data: Data) throws -> Data {
        var offset = bcvclk2Magic.count
        guard data.count > offset + 4 else {
            throw CVCLKImportError.invalidCVCLK("Truncated header length.")
        }
        let hdrLen = Int(data[offset]) << 24 | Int(data[offset + 1]) << 16 | Int(data[offset + 2]) << 8 | Int(data[offset + 3])
        offset += 4
        guard hdrLen > 0 && hdrLen <= 4096 && data.count > offset + hdrLen + 16 + 12 + 16 else {
            throw CVCLKImportError.invalidCVCLK("Invalid BCVCLK2 header size.")
        }
        let headerBytes = data.subdata(in: offset..<(offset + hdrLen))
        offset += hdrLen
        let salt = data.subdata(in: offset..<(offset + 16))
        offset += 16
        let iv = data.subdata(in: offset..<(offset + 12))
        offset += 12
        let tag = data.subdata(in: offset..<(offset + 16))
        offset += 16
        let ciphertext = data.subdata(in: offset..<data.count)

        let ikm = SymmetricKey(data: hexToData(transportKeyHex))
        let derivedKey = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: ikm,
            salt: salt,
            info: Data("cvclk-v2".utf8),
            outputByteCount: 32
        )

        let nonce = try AES.GCM.Nonce(data: iv)
        let sealed = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
        let gzData = try AES.GCM.open(sealed, using: derivedKey, authenticating: headerBytes)
        return try gunzip(gzData)
    }

    private static func gunzip(_ data: Data) throws -> Data {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        var status = inflateInit2_(&stream, MAX_WBITS + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { throw CVCLKImportError.invalidCVCLK("zlib init failed.") }
        defer { inflateEnd(&stream) }

        var output = Data()
        let chunkSize = 65536
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.bindMemory(to: Bytef.self).baseAddress else { return }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(data.count)

            repeat {
                let written: Int = buffer.withUnsafeMutableBufferPointer { outBuf in
                    stream.next_out = outBuf.baseAddress
                    stream.avail_out = uInt(chunkSize)
                    status = inflate(&stream, Z_NO_FLUSH)
                    return chunkSize - Int(stream.avail_out)
                }
                if written > 0 { output.append(buffer, count: written) }
            } while status == Z_OK
        }

        guard status == Z_STREAM_END else { throw CVCLKImportError.invalidCVCLK("gzip decompression failed.") }
        return output
    }

    private static func hexToData(_ hex: String) -> Data {
        var bytes: [UInt8] = []
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2)
            if let b = UInt8(hex[idx..<next], radix: 16) { bytes.append(b) }
            idx = next
        }
        return Data(bytes)
    }

    private static func decodeBase64Data(_ input: String) -> Data? {
        let cleaned: String
        if let comma = input.firstIndex(of: ","), input[..<comma].contains("base64") {
            cleaned = String(input[input.index(after: comma)...])
        } else {
            cleaned = input
        }
        return Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters)
    }

    private static func audioExtFromDataURL(_ s: String) -> String {
        if s.contains("audio/wav") { return "wav" }
        if s.contains("audio/mp4") { return "m4a" }
        if s.contains("audio/ogg") { return "ogg" }
        return "mp3"
    }

    private static func sanitizeId(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let lowered = raw.lowercased().components(separatedBy: allowed.inverted).joined(separator: "_")
        let trimmed = lowered.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return trimmed.isEmpty ? "character_\(Int(Date().timeIntervalSince1970))" : trimmed
    }
}
