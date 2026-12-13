import Foundation

/// Pure-Foundation RFC 4122 UUIDv5 generator (SHA-1 based, no external crypto dependencies).
public enum DeterministicUUID {
    public static let focusNamespace = UUID(uuidString: "A5E2B79E-7C64-4821-8E8B-B17B20D58901")!
    public static let dsaProblemNamespace = UUID(uuidString: "B6F19C3A-2D40-41F5-A890-332B8F7E1204")!
    public static let dsaRevisionNamespace = UUID(uuidString: "C7A32018-5E12-4F99-9102-8871A2F90C11")!

    public static func v5(namespace: UUID, name: String) -> UUID {
        var input = Data()
        withUnsafeBytes(of: namespace.uuid) { bytes in
            input.append(contentsOf: bytes)
        }
        input.append(contentsOf: Data(name.utf8))

        let digest = sha1(input)
        var bytes = [UInt8](digest.prefix(16))
        // Version 5 (0101xxxx)
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        // RFC 4122 variant (10xxxxxx)
        bytes[8] = (bytes[8] & 0x3F) | 0x80

        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    // MARK: - Self-contained FIPS 180-4 SHA-1

    private static func sha1(_ data: Data) -> [UInt8] {
        var message = [UInt8](data)
        let bitLength = UInt64(message.count) * 8

        message.append(0x80)
        while (message.count % 64) != 56 {
            message.append(0x00)
        }
        for shift in stride(from: 56, through: 0, by: -8) {
            message.append(UInt8((bitLength >> shift) & 0xFF))
        }

        var h0: UInt32 = 0x67452301
        var h1: UInt32 = 0xEFCDAB89
        var h2: UInt32 = 0x98BADCFE
        var h3: UInt32 = 0x10325476
        var h4: UInt32 = 0xC3D2E1F0

        var words = [UInt32](repeating: 0, count: 80)

        for chunkStart in stride(from: 0, to: message.count, by: 64) {
            for i in 0..<16 {
                let idx = chunkStart + i * 4
                words[i] = (UInt32(message[idx]) << 24)
                    | (UInt32(message[idx + 1]) << 16)
                    | (UInt32(message[idx + 2]) << 8)
                    | UInt32(message[idx + 3])
            }
            for i in 16..<80 {
                let x = words[i - 3] ^ words[i - 8] ^ words[i - 14] ^ words[i - 16]
                words[i] = rotateLeft(x, by: 1)
            }

            var a = h0
            var b = h1
            var c = h2
            var d = h3
            var e = h4

            for i in 0..<80 {
                let f: UInt32
                let k: UInt32
                switch i {
                case 0..<20:
                    f = (b & c) | ((~b) & d)
                    k = 0x5A827999
                case 20..<40:
                    f = b ^ c ^ d
                    k = 0x6ED9EBA1
                case 40..<60:
                    f = (b & c) | (b & d) | (c & d)
                    k = 0x8F1BBCDC
                default:
                    f = b ^ c ^ d
                    k = 0xCA62C1D6
                }

                let temp = rotateLeft(a, by: 5) &+ f &+ e &+ k &+ words[i]
                e = d
                d = c
                c = rotateLeft(b, by: 30)
                b = a
                a = temp
            }

            h0 = h0 &+ a
            h1 = h1 &+ b
            h2 = h2 &+ c
            h3 = h3 &+ d
            h4 = h4 &+ e
        }

        var output = [UInt8]()
        output.reserveCapacity(20)
        for word in [h0, h1, h2, h3, h4] {
            output.append(UInt8((word >> 24) & 0xFF))
            output.append(UInt8((word >> 16) & 0xFF))
            output.append(UInt8((word >> 8) & 0xFF))
            output.append(UInt8(word & 0xFF))
        }
        return output
    }

    private static func rotateLeft(_ value: UInt32, by count: UInt32) -> UInt32 {
        (value << count) | (value >> (32 - count))
    }
}
