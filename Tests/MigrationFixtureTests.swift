import XCTest

/// 3.112：老版本备份夹具回归。保证 schema 1/2/3 的迁移入口一直能通过检查，坏校验和会被拦下。
final class MigrationFixtureTests: XCTestCase {
    private var fixtureDir: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
    }

    private func load(_ name: String) throws -> Data {
        try Data(contentsOf: fixtureDir.appendingPathComponent(name))
    }

    func testSchema1MinimalBackupAccepted() throws {
        let s = try TWBackup.inspect(try load("backup_v1_minimal.json"))
        XCTAssertEqual(s.schema, 1)
        XCTAssertEqual(s.exportedAt, "2025-01-01 10:00")
        XCTAssertFalse(s.hasChecksum)
        XCTAssertEqual(s.sessions, 1)
    }

    func testSchema2LegacyRecordsWithoutMoveCodeAccepted() throws {
        let s = try TWBackup.inspect(try load("backup_v2_legacy_records.json"))
        XCTAssertEqual(s.schema, 2)
        XCTAssertEqual(s.sessions, 1)
        XCTAssertEqual(s.total, 2, "该夹具只有 1 条 sessions 和 1 条 weightLogs")
        XCTAssertFalse(s.hasChecksum)
    }

    func testSchema3FullBackupWithChecksumAccepted() throws {
        let s = try TWBackup.inspect(try load("backup_v3_full_3112.json"))
        XCTAssertEqual(s.schema, 3)
        XCTAssertEqual(s.sessions, 2)
        XCTAssertTrue(s.hasChecksum)
    }

    func testSchema3FixtureTamperIsRejected() throws {
        let data = try load("backup_v3_full_3112.json")
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        root["mood"] = "tampered"
        let tampered = try JSONSerialization.data(withJSONObject: root)
        XCTAssertThrowsError(try TWBackup.inspect(tampered)) { err in
            guard let e = err as? TWBackup.BackupError,
                  case .checksumMismatch = e else {
                return XCTFail("应报 checksumMismatch，实际 \(err)")
            }
        }
    }

    func testFixturesCoverAllLegacySchemas() throws {
        let names = try FileManager.default.contentsOfDirectory(atPath: fixtureDir.path)
        let backups = names.filter { $0.hasPrefix("backup_v") && $0.hasSuffix(".json") }
        XCTAssertGreaterThanOrEqual(backups.count, 3)
        var schemas: Set<Int> = []
        for n in backups {
            let s = try TWBackup.inspect(try load(n))
            schemas.insert(s.schema)
        }
        XCTAssertTrue(schemas.isSuperset(of: [1, 2, 3]))
    }
}
