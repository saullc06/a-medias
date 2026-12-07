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

extension Tests {
    func testTripAndCurrencyIsolation() {
        let names = "Ana,Leo"
        let dinner = Dinner(names: names, payer: "Ana", printed: "40", rows: [
            Product(price: "40", diners: ["Ana","Leo"])
        ], journey: "Lisboa", tipRate: 10)
        var taxi = Dinner(names: names, payer: "Leo", rows: [
            Product(price: "12", diners: ["Ana","Leo"])
        ], journey: "Lisboa", category: "Transporte")
        var pounds = taxi
        pounds.currency = "GBP"
        let reports = Report.grouped([dinner,taxi,pounds], trip: "Lisboa")
        XCTAssertEqual(reports.map(\.code), ["EUR","GBP"])
        XCTAssertEqual(reports.map(\.total), [5600,1200])
        XCTAssertEqual(reports.first?.balances["Ana"],1600)
        XCTAssertEqual(reports.first?.tips,400)
        XCTAssertEqual(reports.first?.categories["Transporte"],1200)
        taxi.fixedTip = "0,01"
        XCTAssertEqual(taxi.total,1201)
        XCTAssertEqual(taxi.balances.values.reduce(0,+),0)
        taxi.fixedTip = "-2"
        XCTAssertNotNil(taxi.problem)
    }

    func testLegacyDinnerAndRounding() throws {
        var meal = Dinner(names: "Ana,Leo", payer: "Leo", rows: [Product(price: "10,05", diners: ["Ana","Leo"])])
        let encoded = try JSONEncoder().encode(meal)
        let decoded = try JSONDecoder().decode(Dinner.self, from: encoded)
        XCTAssertEqual(decoded.code,"EUR")
        XCTAssertEqual(decoded.tip,0)
        meal.tipRate = 10
        XCTAssertEqual(meal.tip,101)
        XCTAssertEqual(meal.total,1106)
    }
}

extension Tests {
    func testTripNamesAndDeletedEntries() {
        let shared = Product(price: "23,90", diners: ["Ana", "Sol"])
        var first = Dinner(names: "Ana,Sol", payer: "Ana", rows: [shared], journey: " Roma ")
        var second = first
        second.id = UUID()
        second.journey = "Lisboa"
        first.category = "Ocio"
        var library = LibraryData(history: [first, second])
        XCTAssertEqual(library.trips, ["Lisboa","Roma"])
        XCTAssertEqual(Report.grouped(library.history, trip: "Roma").first?.total, 2390)
        XCTAssertEqual(Report.grouped(library.history).first?.total, 4780)
        library.history.removeFirst()
        XCTAssertEqual(library.trips, ["Lisboa"])
        XCTAssertTrue(Report.grouped(library.history, trip: "Roma").isEmpty)
    }
}
