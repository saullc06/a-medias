import Foundation
import Combine

func cents(_ value: String) -> Int? {
    let raw = value.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    guard raw.range(of: #"^[0-9]{1,8}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil else { return nil }
    let parts = raw.components(separatedBy: ".")
    guard let integer = Int(parts[0]) else { return nil }
    let fraction = parts.count == 2 ? parts[1] : ""
    return integer * 100 + (Int((fraction + "00").prefix(2)) ?? 0)
}

let currencies = ["EUR", "USD", "GBP", "CHF", "MXN", "CAD", "AUD", "BRL", "PEN", "MAD"]

func money(_ value: Int, _ code: String) -> String {
    (Decimal(value) / 100).formatted(.currency(code: code))
}

struct Product: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var price = ""
    var diners: Set<String> = []
    var paidBy = ""
}

struct Dinner: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var title = ""
    var names = ""
    var payer = ""
    var printed = ""
    var rows: [Product] = []
    var pendingNames = ""
    var pendingProducts = ""

    // Optional additions preserve accounts saved by version 1.0.
    var currency: String?
    var journey: String?
    var category: String?
    var expenseDate: Date?
    var tipRate: Int?
    var fixedTip: String?

    var code: String { currency ?? "EUR" }
    var trip: String { (journey ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    var day: Date { expenseDate ?? date }
    var kind: String { category ?? "Comida" }
    var people: [String] {
        names.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
    var validPeople: Bool {
        let list = people
        return (2...100).contains(list.count) && Set(list.map { $0.lowercased() }).count == list.count
    }
    var subtotal: Int { rows.reduce(0) { $0 + (cents($1.price) ?? 0) } }
    var tip: Int {
        if let rate = tipRate { return (subtotal * rate + 50) / 100 }
        return cents(fixedTip ?? "") ?? 0
    }
    var total: Int { subtotal + tip }
    var label: String { title.isEmpty ? people.joined(separator: ", ") : title }
    var problem: String? {
        if !validPeople { return "Añade de 2 a 100 nombres distintos, separados por comas." }
        if rows.isEmpty { return "Añade un producto o escanea el ticket." }
        let group = Set(people)
        for (i, row) in rows.enumerated() {
            let item = "Producto \(i + 1)"
            if (cents(row.price) ?? 0) <= 0 { return item + " · Revisa el precio." }
            if row.diners.isEmpty || !row.diners.isSubset(of: group) { return item + " · Revisa los comensales." }
            if !group.contains(row.paidBy.isEmpty ? payer : row.paidBy) { return item + " · Elige quién pagó." }
        }
        if tipRate == nil, let value = fixedTip, !value.isEmpty, cents(value) == nil {
            return "Revisa la propina. Usa como máximo dos decimales."
        }
        if tip > 0 && !group.contains(payer) { return "Indica quién adelantó la propina en Quién pagó." }
        if !printed.isEmpty && cents(printed) != subtotal { return "El total escrito y la suma de productos son distintos." }
        return nil
    }
    var balances: [String:Int] {
        var net = Dictionary(uniqueKeysWithValues: Set(people).map { ($0, 0) })
        guard problem == nil else { return net }
        func distribute(_ amount: Int, _ paidBy: String, _ members: [String]) {
            net[paidBy, default: 0] += amount
            for (i, name) in members.enumerated() {
                net[name, default: 0] -= amount / members.count + (i < amount % members.count ? 1 : 0)
            }
        }
        if tip > 0 { distribute(tip, payer, people) }
        for row in rows {
            distribute(cents(row.price) ?? 0, row.paidBy.isEmpty ? payer : row.paidBy,
                       people.filter { row.diners.contains($0) })
        }
        return net
    }
    var transfers: [String] { settle(balances, order: people, code: code) }
    var summary: String {
        var lines = ["A Medias · " + label, "Total " + money(total, code) + " · " + code]
        if tip > 0 { lines.append("Propina incluida: " + money(tip, code)) }
        return (lines + transfers).joined(separator: "\n")
    }
    mutating func assign(remaining: Bool) -> Bool {
        let selected = Set(pendingNames.components(separatedBy: ",").filter { !$0.isEmpty })
        guard !selected.isEmpty, selected.isSubset(of: Set(people)) else { return false }
        var indexes = Set<Int>()
        if remaining {
            indexes = Set(rows.indices.filter { rows[$0].diners.isEmpty })
        } else {
            for part in pendingProducts.components(separatedBy: ",") {
                let limits = part.components(separatedBy: "-").map { $0.trimmingCharacters(in: .whitespaces) }
                guard limits.count <= 2, let first = Int(limits[0]), let last = Int(limits.last ?? ""),
                      first >= 1, first <= last, last <= rows.count else { return false }
                indexes.formUnion((first-1)...(last-1))
            }
        }
        guard !indexes.isEmpty else { return false }
        for index in indexes { rows[index].diners = selected }
        pendingNames = ""
        pendingProducts = ""
        return true
    }
}

func settle(_ balances: [String:Int], order people: [String], code: String) -> [String] {
    var net = balances
    var lines: [String] = []
    for debtor in people where net[debtor, default: 0] < 0 {
        for creditor in people where net[creditor, default: 0] > 0 {
            let amount = min(-net[debtor, default: 0], net[creditor, default: 0])
            if amount == 0 { break }
            net[debtor, default: 0] += amount
            net[creditor, default: 0] -= amount
            lines.append("\(debtor) paga \(money(amount, code)) a \(creditor)")
        }
    }
    return lines.isEmpty ? ["Las cuentas están saldadas."] : lines
}

struct Report {
    let code: String
    let bills: [Dinner]
    var total: Int { bills.reduce(0) { $0 + $1.total } }
    var tips: Int { bills.reduce(0) { $0 + $1.tip } }
    var categories: [String:Int] {
        bills.reduce(into: [:]) { $0[$1.kind, default: 0] += $1.total }
    }
    var balances: [String:Int] {
        var net: [String:Int] = [:]
        for bill in bills {
            for (person, amount) in bill.balances { net[person, default: 0] += amount }
        }
        return net
    }
    var transfers: [String] {
        let net = balances
        return settle(net, order: net.keys.sorted(), code: code)
    }
    static func grouped(_ history: [Dinner], trip: String? = nil) -> [Report] {
        let selected = history.filter { trip == nil || $0.trip == trip }
        let groups = Dictionary(grouping: selected, by: \.code)
        return groups.keys.sorted().map { Report(code: $0, bills: (groups[$0] ?? []).sorted { $0.day > $1.day }) }
    }
}

struct Group: Codable, Identifiable, Equatable {
    var id = UUID()
    let name: String
    let members: String
}

struct LibraryData: Codable, Equatable {
    var draft = Dinner()
    var history: [Dinner] = []
    var groups: [Group] = []
    var quickPrice = ""
    var quickCount = 2
    var groupTitle = ""
    var quickCurrency: String?
    var welcomed: Bool?
    var trips: [String] { Set(history.map(\.trip).filter { !$0.isEmpty }).sorted() }
    mutating func archive() {
        guard draft.problem == nil else { return }
        draft.date = Date()
        history.insert(draft, at: 0)
        draft = Dinner()
    }
}

final class AccountStore: ObservableObject {
    @Published var data = LibraryData() { didSet { save() } }
    @Published var warning = ""
    private let file = URL.applicationSupportDirectory.appending(path: "cuentas.json")
    private var readable = true
    init() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { data = try JSONDecoder().decode(LibraryData.self, from: Data(contentsOf: file)) }
        catch {
            readable = false
            warning = "No se pudo abrir el archivo. Se conserva el original. Cierra y vuelve a abrir la app antes de editar."
        }
    }
    private func save() {
        guard readable else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(data).write(to: file, options: [.atomic, .completeFileProtection])
            warning = ""
        } catch { warning = "No se pudo guardar. Comprueba el espacio disponible antes de cerrar." }
    }
}
