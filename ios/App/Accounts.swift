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

func euros(_ value: Int) -> String {
    (Decimal(value) / 100).formatted(.currency(code: "EUR"))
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

    var people: [String] {
        names.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
    var validPeople: Bool {
        let list = people
        return (2...100).contains(list.count) && Set(list.map { $0.lowercased() }).count == list.count
    }
    var total: Int { rows.reduce(0) { $0 + (cents($1.price) ?? 0) } }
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
        if !printed.isEmpty && cents(printed) != total { return "El total escrito y la suma de productos son distintos." }
        return nil
    }
    var balances: [String:Int] {
        var net = Dictionary(uniqueKeysWithValues: Set(people).map { ($0, 0) })
        guard problem == nil else { return net }
        for row in rows {
            let amount = cents(row.price) ?? 0
            let members = people.filter { row.diners.contains($0) }
            net[row.paidBy.isEmpty ? payer : row.paidBy, default: 0] += amount
            for (i, name) in members.enumerated() {
                net[name, default: 0] -= amount / members.count + (i < amount % members.count ? 1 : 0)
            }
        }
        return net
    }
    var transfers: [String] {
        var net = balances
        var lines: [String] = []
        for debtor in people where net[debtor, default: 0] < 0 {
            for creditor in people where net[creditor, default: 0] > 0 {
                let amount = min(-net[debtor, default: 0], net[creditor, default: 0])
                if amount == 0 { break }
                net[debtor, default: 0] += amount
                net[creditor, default: 0] -= amount
                lines.append("\(debtor) paga \(euros(amount)) a \(creditor)")
            }
        }
        return lines.isEmpty ? ["Las cuentas están saldadas."] : lines
    }
    var summary: String {
        (["A Medias · " + label, "Total " + euros(total)] + transfers).joined(separator: "\n")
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
