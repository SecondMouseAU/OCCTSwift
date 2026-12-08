import Foundation
import Testing

@testable import OCCTSwift

@Suite("ReferenceArray Tests")
struct ReferenceArrayTests {
    @Test func setAndGet() {
        guard let doc = Document.create() else { return }
        let refs: [Int32] = [400, 401, 402]
        #expect(doc.setReferenceArray(tag: 370, refTags: refs))
        if let result = doc.referenceArray(tag: 370) {
            #expect(result.count == 3)
            #expect(result[0] == 400)
            #expect(result[1] == 401)
            #expect(result[2] == 402)
        }
    }

    @Test func hasReferenceArray() {
        guard let doc = Document.create() else { return }
        #expect(!doc.hasReferenceArray(tag: 371))
        _ = doc.setReferenceArray(tag: 371, refTags: [500])
        #expect(doc.hasReferenceArray(tag: 371))
    }

    // A loaded array can have unset slots: OCCT's writers skip an unset slot, and the XML reader
    // fills slots from the front without checking how many entries it was given.
    @Test func unsetSlotsFromXmlReadAsNil() throws {
        let path = NSTemporaryDirectory() + "refarray_\(UUID().uuidString).xml"
        defer { try? FileManager.default.removeItem(atPath: path) }
        let doc = try #require(Document.create(format: "XmlOcaf"))
        #expect(doc.setReferenceArray(tag: 370, refTags: [400, 401, 402]))
        #expect(doc.saveOCAF(to: path) == .ok)
        // FileManager, not String's file calls: an atomic write is not supported on wasm.
        let saved = try #require(FileManager.default.contents(atPath: path))
        let xml = try #require(String(data: saved, encoding: .utf8))

        // Control: the unedited file reads back whole.
        let whole = try #require(Document.loadOCAF(from: path).document)
        #expect(whole.referenceArray(tag: 370) == [400, 401, 402])

        // One entry missing, then all three, with the bounds still saying 1...3.
        for dropped in [1, 3] {
            let edited = Data(try removingEntries(dropped, from: xml).utf8)
            #expect(FileManager.default.createFile(atPath: path, contents: edited))
            let loaded = try #require(Document.loadOCAF(from: path).document)
            #expect(loaded.hasReferenceArray(tag: 370))
            #expect(loaded.referenceArray(tag: 370) == nil, "\(dropped) entries removed")
        }
    }

    // The binary reader stops at the first missing entry and leaves the rest of the slots unset.
    @Test func unsetSlotFromBinaryReadsAsNil() throws {
        let path = NSTemporaryDirectory() + "refarray_\(UUID().uuidString).cbf"
        defer { try? FileManager.default.removeItem(atPath: path) }
        let doc = try #require(Document.create(format: "BinOcaf"))
        #expect(doc.setReferenceArray(tag: 370, refTags: [400, 401]))
        #expect(doc.saveOCAF(to: path) == .ok)
        var bytes = Array(try #require(FileManager.default.contents(atPath: path)))

        // Raise the array's stored upper bound from 2 to 3. Its record, with the bounds 1 and 2, is
        // in the data section at the end of the file: the same bytes also occur in the header.
        let bounds: [UInt8] = [1, 0, 0, 0, 2, 0, 0, 0]
        let record = try #require(
            (0...(bytes.count - bounds.count)).last {
                Array(bytes[$0..<($0 + bounds.count)]) == bounds
            })
        bytes[record + 4] = 3
        #expect(FileManager.default.createFile(atPath: path, contents: Data(bytes)))

        let loaded = try #require(Document.loadOCAF(from: path).document)
        #expect(loaded.hasReferenceArray(tag: 370))
        #expect(loaded.referenceArray(tag: 370) == nil)
    }

    private func removingEntries(_ count: Int, from xml: String) throws -> String {
        var result = xml
        for _ in 0..<count {
            let open = try #require(result.range(of: "<TDataStd_ReferenceArray"))
            let close = try #require(
                result.range(
                    of: "</TDataStd_ReferenceArray>", range: open.upperBound..<result.endIndex))
            let last = try #require(
                result.range(
                    of: "<string", options: .backwards, range: open.upperBound..<close.lowerBound))
            result.removeSubrange(last.lowerBound..<close.lowerBound)
        }
        return result
    }
}
