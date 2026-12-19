import Foundation

enum PrinterProtocol {
    static let width = 384
    static let bytesPerRow = width / 8
    static let tearRows = 96
    static let maxContentRows = 448
    static let maxFrameLength = bytesPerRow + 8
    static let statusQuery = request(0xA3, [0])

    enum Reply: Equatable {
        case status(flags: UInt8)
        case flow(paused: Bool)
    }

    enum ProtocolError: LocalizedError {
        case invalidRows
        case invalidReply

        var errorDescription: String? {
            switch self {
            case .invalidRows: "The print must contain 1–\(PrinterProtocol.maxContentRows) rows of \(PrinterProtocol.width) dots."
            case .invalidReply: "The printer returned an invalid or unsupported reply."
            }
        }
    }

    struct ReplyBuffer {
        private var bytes: [UInt8] = []

        mutating func append(_ chunk: Data) throws -> [Reply] {
            guard bytes.count + chunk.count <= 512 else { throw ProtocolError.invalidReply }
            bytes.append(contentsOf: chunk)
            var replies: [Reply] = []
            while bytes.count >= 6 {
                guard bytes[0] == 0x51, bytes[1] == 0x78, bytes[3] == 1, bytes[5] == 0 else {
                    throw ProtocolError.invalidReply
                }
                let command = bytes[2]
                let count = Int(bytes[4])
                guard (command == 0xA3 && count == 3) || (command == 0xAE && count == 1) else {
                    throw ProtocolError.invalidReply
                }
                let end = 6 + count
                guard bytes.count >= end + 2 else { break }
                guard bytes[end] == crc(Data(bytes[6..<end])), bytes[end + 1] == 0xFF else {
                    throw ProtocolError.invalidReply
                }
                replies.append(command == 0xA3 ? .status(flags: bytes[6]) : .flow(paused: bytes[6] != 0))
                bytes.removeFirst(end + 2)
            }
            return replies
        }
    }

    static func jobFrames(rows: [Data]) throws -> [Data] {
        guard !rows.isEmpty, rows.count <= maxContentRows, rows.allSatisfy({ $0.count == bytesPerRow }) else {
            throw ProtocolError.invalidRows
        }
        let feed = request(0xA2, Data(count: bytesPerRow))
        return [
            request(0xA4, [0x33]),
            request(0xAF, [0xB0, 0x36]),
            request(0xBE, [0]),
            request(0xBD, [0x14])
        ] + rows.map { request(0xA2, $0) } + Array(repeating: feed, count: tearRows) + [
            request(0xBD, [0]),
            statusQuery
        ]
    }

    static func crc(_ payload: Data) -> UInt8 {
        var value: UInt8 = 0
        for byte in payload {
            value ^= byte
            for _ in 0..<8 {
                let highBit = value & 0x80 != 0
                value <<= 1
                if highBit { value ^= 0x07 }
            }
        }
        return value
    }

    private static func request(_ command: UInt8, _ payload: [UInt8]) -> Data {
        request(command, Data(payload))
    }

    private static func request(_ command: UInt8, _ payload: Data) -> Data {
        Data([0x51, 0x78, command, 0, UInt8(payload.count), 0]) + payload + Data([crc(payload), 0xFF])
    }
}
