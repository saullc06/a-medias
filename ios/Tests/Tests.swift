import XCTest
@testable import AMedias

final class Tests: XCTestCase {
    func testEight() throws {
        let people = "Javi,Luz,Eva,Mar,Leo,Pau,Sol,Ana"
        var bill = Dinner(names: people, payer: "Ana", printed: "237,01")
        bill.rows = ["100","12","39","9,01","45","24","8"].map { Product(price: $0) }
        for (numbers,names) in [("1,2","Ana,Javi"),("3-4","Luz,Eva,Mar"),("5","Leo,Pau,Sol"),("",people)] {
            bill.pendingProducts = numbers
            bill.pendingNames = names
            XCTAssertTrue(bill.assign(remaining: numbers.isEmpty))
        }
        XCTAssertNil(bill.problem)
        XCTAssertEqual(bill.total, 23701)
        XCTAssertEqual(bill.balances["Ana"], 17701)
        XCTAssertEqual(bill.balances["Luz"], -2001)
        XCTAssertEqual(bill.balances.values.reduce(0,+), 0)
        var library = LibraryData(draft: bill)
        library.archive()
        XCTAssertEqual(library.history.count, 1)
        XCTAssertTrue(library.draft.rows.isEmpty)
        let json = try JSONEncoder().encode(library)
        XCTAssertEqual(try JSONDecoder().decode(LibraryData.self, from: json), library)
    }
    func testReadTicket() {
        let result = Receipt.parse(["Total 15,40", "Café 3,40 €","Pizza 12.00","IVA 1,40","Cambio 4,60"])
        XCTAssertEqual(result.map(\.title), ["Café","Pizza"])
        XCTAssertEqual(result.map { cents($0.price) ?? 0 }, [340,1200])
        XCTAssertNil(cents("0.999"))
    }
    func testInvalidBatchAndMultiplePayers() {
        var bill = Dinner(names:"Ana,Leo",payer:"Ana",rows:[
            Product(price:"10",diners:["Ana","Leo"]),
            Product(price:"4",diners:["Ana","Leo"],paidBy:"Leo")
        ])
        bill.pendingNames = "Leo"
        bill.pendingProducts = "1,8"
        XCTAssertFalse(bill.assign(remaining:false))
        XCTAssertEqual(bill.balances["Ana"],300)
        bill.printed = "15"
        XCTAssertNotNil(bill.problem)
    }
}
