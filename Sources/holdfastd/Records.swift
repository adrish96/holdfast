import Foundation
import HoldfastCore

/// The two clocks at one moment. `continuous` cannot be changed by anyone, but starts again when the Mac does.
struct Checkpoint: Codable, Equatable, Sendable {
    var wall: Double, continuous: Double, boot: String
}

/// `state.json`: the block, readable only by the service. Its length is always `end - start`.
struct BlockRecord: Codable, Equatable, Sendable {
    var sites: [String], start: Double, end: Double, checkpoint: Checkpoint
    /// When the emergency exit is ready, on the continuous clock of that boot. Nil when nobody asked for it.
    var exitWait: Double?

    /// Time left, counted on the continuous clock. Valid only within the same boot.
    func remaining(_ continuous: Double) -> Double { end - checkpoint.wall - (continuous - checkpoint.continuous) }

    /// The record with its sites, or nil if anything about it cannot be right. Never guess an end time.
    static func read(_ data: Data, continuous: Double, boot: String) -> (record: BlockRecord, sites: [Site])? {
        guard var record = try? JSONDecoder().decode(BlockRecord.self, from: data) else { return nil }
        let sites = record.sites.compactMap { try? Site($0) }, mark = record.checkpoint
        guard sites.count == record.sites.count, (1...mostSites).contains(sites.count),
              [record.start, record.end, mark.wall, mark.continuous].allSatisfy(\.isFinite),
              record.end - record.start >= Double(blockLength.lowerBound) - 0.5, record.end - record.start <= Double(blockLength.upperBound) + 0.5,
              mark.wall <= record.end, mark.wall >= record.start - 1.5,
              mark.boot != boot || mark.continuous <= continuous else { return nil }
        // An exit time from before a restart, or one that makes no sense, means a full new wait. It is never "ready".
        if let ready = record.exitWait, mark.boot != boot || !(0...(continuous + exitTime)).contains(ready) { record.exitWait = continuous + exitTime }
        return (record, sites)
    }
}

extension BlockRecord {
    /// A damaged exit time must not end the block, so it is read apart from the rest.
    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(sites: fields.decode([String].self, forKey: .sites), start: fields.decode(Double.self, forKey: .start),
                      end: fields.decode(Double.self, forKey: .end), checkpoint: fields.decode(Checkpoint.self, forKey: .checkpoint))
        if fields.contains(.exitWait) { exitWait = (try? fields.decode(Double.self, forKey: .exitWait)) ?? -1 }
    }
}
