import XCTest
@testable import ObecnoEmployee

@MainActor
final class LeaveStatusTests: XCTestCase {
    func testParseCanon() {
        XCTAssertEqual(LeaveStatus.parse("approved"), .approved)
        XCTAssertEqual(LeaveStatus.parse("Accepted"), .approved)
        XCTAssertEqual(LeaveStatus.parse("rejected"), .rejected)
        XCTAssertEqual(LeaveStatus.parse("denied"), .rejected)
        XCTAssertEqual(LeaveStatus.parse("pending"), .pending)
        XCTAssertEqual(LeaveStatus.parse("cancelled"), .cancelled)
        XCTAssertEqual(LeaveStatus.parse("weird"), .unknown)
    }

    func testParseLeavesEnrichedFields() {
        let json: [String: Any] = [
            "data": [
                [
                    "id": "lv_1",
                    "leave_type_id": "type_casual",
                    "leave_type": "Casual",
                    "from_date": "2026-04-01",
                    "to_date": "2026-04-03",
                    "approval_status": "pending",
                    "reason": "Family",
                    "document_name": "note.pdf",
                    "created_at": "2026-03-20",
                ],
            ],
        ]
        let leaves = LeavesViewModel.parseLeaves(json)
        XCTAssertEqual(leaves.count, 1)
        XCTAssertEqual(leaves[0].typeId, "type_casual")
        XCTAssertEqual(leaves[0].startDate, "2026-04-01")
        XCTAssertEqual(leaves[0].endDate, "2026-04-03")
        XCTAssertEqual(leaves[0].status, .pending)
        XCTAssertEqual(leaves[0].documentName, "note.pdf")
        XCTAssertEqual(leaves[0].dayCount, 3)
        XCTAssertFalse(leaves[0].timeline.isEmpty)
    }

    func testParseTypesAndBalancesSummary() {
        let json: [String: Any] = [
            "data": [
                [
                    "id": "1",
                    "name": "Casual Leave",
                    "available": 8,
                    "total": 12,
                    "requires_document": false,
                ],
                [
                    "id": "2",
                    "name": "Sick Leave",
                    "remaining": 3,
                    "allocated": 10,
                    "document_required": true,
                ],
            ],
        ]
        let types = LeavesViewModel.parseTypes(json)
        XCTAssertEqual(types.count, 2)
        XCTAssertEqual(types[0].available, 8)
        XCTAssertEqual(types[0].total, 12)
        XCTAssertTrue(types[1].requiresDocument)

        let summary = LeaveBalancesSummary.fromTypes(types)
        XCTAssertEqual(summary.casualAvailable, 8)
        XCTAssertEqual(summary.casualTotal, 12)
        XCTAssertEqual(summary.sickAvailable, 3)
        XCTAssertEqual(summary.sickTotal, 10)
        XCTAssertEqual(summary.allAvailable, 11)
    }

    func testApplyBodyDualDateKeys() {
        let draft = LeaveApplyDraft(
            localId: "local_1",
            action: .apply,
            typeId: "t1",
            typeName: "Casual",
            startDate: "2026-05-01",
            endDate: "2026-05-02",
            reason: "Trip",
            leaveId: nil,
            documentName: "doc.pdf"
        )
        let body = LeavesViewModel.applyBody(from: draft)
        XCTAssertEqual(body["from_date"] as? String, "2026-05-01")
        XCTAssertEqual(body["to_date"] as? String, "2026-05-02")
        XCTAssertEqual(body["start_date"] as? String, "2026-05-01")
        XCTAssertEqual(body["end_date"] as? String, "2026-05-02")
        XCTAssertEqual(body["leave_type_id"] as? String, "t1")
        XCTAssertEqual(body["document_name"] as? String, "doc.pdf")
    }

    func testParseHolidaysObjects() {
        let json: [String: Any] = [
            "data": [
                ["date": "2026-12-25", "name": "Christmas", "days": 1],
            ],
        ]
        let holidays = LeavesViewModel.parseHolidays(json)
        XCTAssertEqual(holidays.count, 1)
        XCTAssertEqual(holidays[0].name, "Christmas")
        XCTAssertEqual(holidays[0].date, "2026-12-25")
    }
}
