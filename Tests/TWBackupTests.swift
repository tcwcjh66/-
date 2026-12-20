import XCTest

final class TWBackupTests: XCTestCase {
    private func root(schema: Int = 3, checksum: Bool = true) -> [String: Any] {
        var r: [String: Any] = [
            "app": "Persist",
            "schemaVersion": schema,
            "exportedAt": "2026-12-20T10:00:00",
            "meals": [["id": "1"], ["id": "2"]],
            "sessions": [["id": "s1"]],
            "weightLogs": [["kg": 70], ["kg": 69.5], ["kg": 69]],
            "dailyLogs": [],
            "customFoods": [["name": "鸡胸肉"]]
        ]
        if checksum, let d = TWBackup.digest(r) { r["checksum"] = d }
        return r
    }

    private func data(_ r: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: r)
    }

    func testDigestIgnoresChecksumAndKeyOrder() {
        let a = root(checksum: false)
        let b = root(checksum: false)
        XCTAssertEqual(TWBackup.digest(a), TWBackup.digest(b))
        var tampered = a
        tampered["weightLogs"] = [["kg": 99]]
        XCTAssertNotEqual(TWBackup.digest(a), TWBackup.digest(tampered))
    }

    func testInspectValidSchema3() throws {
        let s = try TWBackup.inspect(try data(root()))
        XCTAssertEqual(s.schema, 3)
        XCTAssertTrue(s.hasChecksum)
        XCTAssertEqual(s.meals, 2)
        XCTAssertEqual(s.sessions, 1)
        XCTAssertEqual(s.weightLogs, 3)
        XCTAssertEqual(s.customFoods, 1)
        XCTAssertEqual(s.total, 7)
        XCTAssertEqual(s.exportedAt, "2026-12-20T10:00:00")
    }

    func testInspectLegacySchema2WithoutChecksum() throws {
        let s = try TWBackup.inspect(try data(root(schema: 2, checksum: false)))
        XCTAssertEqual(s.schema, 2)
        XCTAssertFalse(s.hasChecksum)
        XCTAssertEqual(s.sessions, 1)
    }

    func testInspectRejectsBadJSON() {
        XCTAssertThrowsError(try TWBackup.inspect(Data("not json".utf8))) { err in
            guard let e = err as? TWBackup.BackupError, case .notJSON = e else { return XCTFail("wrong error: \(err)") }
        }
    }

    func testInspectRejectsOtherApp() throws {
        var r = root(checksum: false)
        r["app"] = "OtherApp"
        XCTAssertThrowsError(try TWBackup.inspect(try data(r))) { err in
            guard let e = err as? TWBackup.BackupError, case .notPersist = e else { return XCTFail("wrong error: \(err)") }
        }
    }

    func testInspectRejectsNewerSchema() throws {
        var r = root(checksum: false)
        r["schemaVersion"] = 9
        XCTAssertThrowsError(try TWBackup.inspect(try data(r))) { err in
            guard let e = err as? TWBackup.BackupError, case .newerSchema(let v) = e, v == 9 else { return XCTFail("wrong error: \(err)") }
        }
    }

    func testInspectRejectsTamperedChecksum() throws {
        var r = root()
        r["meals"] = [["id": "1"], ["id": "2"], ["id": "3"]]
        XCTAssertThrowsError(try TWBackup.inspect(try data(r))) { err in
            guard let e = err as? TWBackup.BackupError, case .checksumMismatch = e else { return XCTFail("wrong error: \(err)") }
        }
    }

    func testInspectRequiresChecksumForSchema3() throws {
        XCTAssertThrowsError(try TWBackup.inspect(try data(root(schema: 3, checksum: false)))) { err in
            guard let e = err as? TWBackup.BackupError, case .checksumMismatch = e else { return XCTFail("wrong error: \(err)") }
        }
    }

    func testInspectRejectsLegacyFileWithBadChecksum() throws {
        var r = root(schema: 2, checksum: true)
        r["checksum"] = "deadbeef"
        XCTAssertThrowsError(try TWBackup.inspect(try data(r))) { err in
            guard let e = err as? TWBackup.BackupError, case .checksumMismatch = e else { return XCTFail("wrong error: \(err)") }
        }
    }

}
