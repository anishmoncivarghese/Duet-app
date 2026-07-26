import CryptoKit
import Foundation

/// Streaming file-level encryption built on ChaChaPoly.
///
/// Layout of the encrypted file:
///   [4-byte big-endian chunk_count]
///   for each chunk:
///     [4-byte big-endian sealed_length] [sealed_bytes]
///
/// Each chunk is independently sealed (nonce + ciphertext + tag are part of the sealed bytes).
/// Chunk size is fixed at 64 KiB plaintext.
enum AssetCrypto {
    private static let chunkSize = 64 * 1024

    static func encryptFile(at source: URL, to destination: URL, using key: SymmetricKey) async throws {
        let plaintext = try Data(contentsOf: source, options: .mappedIfSafe)
        var output = Data()
        let totalChunks = (plaintext.count + chunkSize - 1) / chunkSize
        var header = UInt32(totalChunks).bigEndian
        output.append(Data(bytes: &header, count: 4))

        var offset = 0
        while offset < plaintext.count {
            let end = min(offset + chunkSize, plaintext.count)
            let slice = plaintext[offset..<end]
            let sealed = try ChaChaPoly.seal(slice, using: key).combined
            var len = UInt32(sealed.count).bigEndian
            output.append(Data(bytes: &len, count: 4))
            output.append(sealed)
            offset = end
        }
        try output.write(to: destination)
    }

    static func decryptFile(at source: URL, to destination: URL, using key: SymmetricKey) async throws {
        let data = try Data(contentsOf: source, options: .mappedIfSafe)
        guard data.count >= 4 else { throw AssetCryptoError.malformed }

        var output = Data()
        let chunkCount = data[0..<4].withUnsafeBytes { $0.load(as: UInt32.self) }.bigEndianValue
        var cursor = 4
        for _ in 0..<chunkCount {
            guard cursor + 4 <= data.count else { throw AssetCryptoError.malformed }
            let sliceEnd = cursor + 4
            let len = data[cursor..<sliceEnd].withUnsafeBytes { $0.load(as: UInt32.self) }.bigEndianValue
            cursor += 4
            guard cursor + Int(len) <= data.count else { throw AssetCryptoError.malformed }
            let sealedBytes = data[cursor..<(cursor + Int(len))]
            let sealed = try ChaChaPoly.SealedBox(combined: sealedBytes)
            let plain = try ChaChaPoly.open(sealed, using: key)
            output.append(plain)
            cursor += Int(len)
        }
        try output.write(to: destination)
    }
}

enum AssetCryptoError: Error { case malformed }

private extension UInt32 {
    var bigEndianValue: UInt32 { UInt32(bigEndian: self) }
}
