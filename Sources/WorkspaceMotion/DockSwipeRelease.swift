import CoreGraphics
import Foundation

/// macOS 27 reads Dock swipe velocity from the IOHID records embedded in the
/// serialized CGEvent. Keep the event and change only its final velocity.
struct DockSwipeRelease {
    enum Axis: UInt8 { case horizontal = 1, vertical = 2 }

    private static let payloadTag: [UInt8] = [0x10, 0x6D]
    private static let queueHeaderLength = 28
    private static let swipeRecordLength = 40
    private static let velocityRecordLength = 28
    private static let fixedPointScale = 65536.0

    let axis: Axis
    let progress: Double
    let velocity: Double
    private let data: Data
    private let velocityOffset: Int

    init?(_ event: CGEvent) {
        guard let data = event.data else { return nil }
        self.init(data: data as Data)
    }

    init?(bytes: [UInt8]) {
        self.init(data: Data(bytes))
    }

    private init?(data: Data) {
        guard let release = data.withUnsafeBytes({ Self.parse($0) }) else { return nil }
        self.data = data
        axis = release.axis
        progress = release.progress
        velocity = release.velocity
        velocityOffset = release.offset
    }

    private static func parse(_ bytes: UnsafeRawBufferPointer)
        -> (axis: Axis, progress: Double, velocity: Double, offset: Int)? {
        let minimumPayloadLength = Self.queueHeaderLength + Self.swipeRecordLength + Self.velocityRecordLength
        guard bytes.count >= 8 + minimumPayloadLength, bytes.prefix(4).elementsEqual([0, 0, 0, 2]) else {
            return nil
        }

        for tag in 6...(bytes.count - minimumPayloadLength - 2) {
            guard bytes[tag] == Self.payloadTag[0], bytes[tag + 1] == Self.payloadTag[1] else { continue }
            let payloadStart = tag + 2
            let payloadLength = Int(bytes[tag - 2]) * 256 + Int(bytes[tag - 1])
            guard payloadLength >= minimumPayloadLength, payloadLength <= bytes.count - payloadStart else {
                continue
            }

            let swipe = payloadStart + Self.queueHeaderLength
            let velocityRecord = swipe + Self.swipeRecordLength
            guard Self.readWord(bytes, at: swipe) == Self.swipeRecordLength,
                  Self.readWord(bytes, at: swipe + 4) == 23,
                  bytes[swipe + 11] == 4,
                  bytes[swipe + 33] == 0, let axis = Axis(rawValue: bytes[swipe + 32]),
                  Self.readWord(bytes, at: velocityRecord) == Self.velocityRecordLength,
                  Self.readWord(bytes, at: velocityRecord + 4) == 9
            else { continue }

            // IOHID records start with a 16-byte common header. Velocity is X, Y, Z.
            let offset = velocityRecord + 16 + (axis == .vertical ? 4 : 0)
            return (axis, decode(bytes, at: swipe + 36), decode(bytes, at: offset), offset)
        }
        return nil
    }

    func replacingVelocity(with speed: Double) -> CGEvent? {
        CGEvent(withDataAllocator: nil, data: updatedData(speed) as CFData)
    }

    func bytes(replacingVelocityWith speed: Double) -> [UInt8] {
        Array(updatedData(speed))
    }

    private func updatedData(_ speed: Double) -> Data {
        let fixed = UInt32(bitPattern: Int32(speed * Self.fixedPointScale))
        var updated = data
        for byte in 0..<4 {
            updated[velocityOffset + byte] = UInt8(truncatingIfNeeded: fixed >> (byte * 8))
        }
        return updated
    }

    private static func decode(_ bytes: UnsafeRawBufferPointer, at index: Int) -> Double {
        Double(Int32(bitPattern: readWord(bytes, at: index))) / fixedPointScale
    }

    private static func readWord(_ bytes: UnsafeRawBufferPointer, at index: Int) -> UInt32 {
        UInt32(bytes[index]) | UInt32(bytes[index + 1]) << 8
            | UInt32(bytes[index + 2]) << 16 | UInt32(bytes[index + 3]) << 24
    }
}
