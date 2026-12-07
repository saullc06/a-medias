import SwiftUI

@main
struct AMediasApp: App {
    @StateObject private var store = AccountStore()
    @State private var tab = 0
    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                NavigationStack { Editor(data: $store.data) }
                    .tabItem { Label("Cuenta", systemImage: "receipt") }.tag(0)
                NavigationStack { Quick(data: $store.data) }
                    .tabItem { Label("Dividir", systemImage: "divide.circle") }.tag(1)
                NavigationStack { Reports(data: $store.data, tab: $tab) }
                    .tabItem { Label("Viajes", systemImage: "suitcase") }.tag(3)
                NavigationStack { Statistics(history: store.data.history) }
                    .tabItem { Label("Estadísticas", systemImage: "chart.bar.fill") }.tag(4)
                NavigationStack { Saved(data: $store.data, tab: $tab) }
                    .tabItem { Label("Mis cuentas", systemImage: "clock.arrow.circlepath") }.tag(2)
            }
            .tint(Brand.accent)
            .fullScreenCover(isPresented: Binding(
                get: { store.data.welcomed != true },
                set: { if !$0 { store.data.welcomed = true } }
            )) {
                Welcome { destination in
                    tab = destination
                    store.data.welcomed = true
                }
            }
            .safeAreaInset(edge: .top) {
                if !store.warning.isEmpty { Text(store.warning).padding().background(.orange).foregroundStyle(.black) }
            }
        }
    }
}

struct AmountCard: View {
    let caption: String
    let amount: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(caption, systemImage: "divide.circle.fill").font(.headline)
            Text(amount).font(.largeTitle.bold()).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Brand.lime)
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.pine)
        .listRowInsets(EdgeInsets())
    }
}

struct Quick: View {
    @Binding var data: LibraryData
    var body: some View {
        Form {
            let code = data.quickCurrency ?? "EUR"
            Section("A partes iguales") {
                CurrencyPicker(value: $data.quickCurrency)
                TextField("Total", text: $data.quickPrice).keyboardType(.decimalPad)
                Stepper("Personas: \(data.quickCount)", value: $data.quickCount, in: 1...100)
            }
            if let amount = cents(data.quickPrice), amount > 0 {
                let count = data.quickCount
                let base = amount / count
                let extra = amount % count
                if extra == 0 {
                    AmountCard(caption: "Por persona", amount: money(base, code))
                } else {
                    AmountCard(caption: "Reparto exacto", amount: "\(extra) × \(money(base+1, code))\n\(count-extra) × \(money(base, code))")
                    Text("El primer grupo aporta un céntimo más por persona para cuadrar el total.")
                }
            } else if !data.quickPrice.isEmpty { Text("Usa un importe positivo con hasta dos decimales.") }
        }.navigationTitle("Dividir").scrollDismissesKeyboard(.immediately)
    }
}

struct Members: View {
    let people: [String]
    @Binding var chosen: Set<String>
    var body: some View {
        ForEach(people, id: \.self) { name in
            Toggle(name, isOn: Binding(
                get: { chosen.contains(name) },
                set: { selected in
                    if selected { chosen.insert(name) } else { chosen.remove(name) }
                }
            ))
        }
        Button("Marcar a todos") { chosen = Set(people) }
    }
}

extension Product {
    func detail(currency: String) -> String {
        let amount = price.isEmpty ? "Falta precio" : price + " " + currency
        let names = diners.isEmpty ? "Sin asignar" : diners.sorted().joined(separator: ", ")
        return amount + " · " + names
    }
}

struct Editor: View {
    @Binding var data: LibraryData
    @State private var reset = false
    @State private var notice = ""
    @State private var saved = false
    var bill: Dinner { data.draft }
    var body: some View {
        Form {
            AmountCard(caption: "Total · " + bill.code, amount: money(bill.total, bill.code))
            BillOptions(bill: $data.draft, trips: data.trips)
            if saved { Text("Cuenta guardada en Mis cuentas.").foregroundStyle(.secondary) }
            Section("Tu grupo") {
                TextField("Nombre del gasto (opcional)", text: $data.draft.title)
                TextField("Ana, Luis, Marta", text: $data.draft.names, axis: .vertical).autocorrectionDisabled()
                if bill.validPeople {
                    Picker("Quién pagó", selection: $data.draft.payer) {
                        Text("Elegir").tag("")
                        ForEach(bill.people, id: \.self) { Text($0).tag($0) }
                    }
                    if !data.groups.contains(where: { $0.members == bill.names }) {
                        TextField("Nombre del grupo favorito", text: $data.groupTitle)
                        Button("Guardar grupo favorito") {
                            let name = data.groupTitle.trimmingCharacters(in: .whitespaces)
                            data.groups.append(Group(name: name.isEmpty ? bill.names : name, members: bill.names))
                            data.groupTitle = ""
                        }
                    }
                } else { Text("Escribe nombres distintos separados por comas.").font(.callout) }
            }
            CaptureControls(bill: $data.draft).id(bill.id)
            if bill.validPeople && !bill.rows.isEmpty { batch }
            Section("Productos") {
                ForEach($data.draft.rows) { $row in
                    let number = (bill.rows.firstIndex(where: { $0.id == row.id }) ?? 0) + 1
                    DisclosureGroup {
                        TextField("Producto (opcional)", text: $row.title)
                        TextField("Importe", text: $row.price).keyboardType(.decimalPad)
                        if bill.validPeople {
                            Members(people: bill.people, chosen: $row.diners)
                            Picker("Pagó", selection: $row.paidBy) {
                                Text("Pagador general").tag("")
                                ForEach(bill.people, id: \.self) { Text($0).tag($0) }
                            }
                        }
                    } label: {
                        VStack(alignment: .leading) {
                            Text("\(number). " + (row.title.isEmpty ? "Producto" : row.title))
                            Text(row.detail(currency: bill.code))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }.onDelete { data.draft.rows.remove(atOffsets: $0) }
                Button { data.draft.rows.append(Product()) } label: { Label("Añadir producto", systemImage: "plus.circle") }
                TextField("Total antes de propina (opcional)", text: $data.draft.printed).keyboardType(.decimalPad)
            }
            TipOptions(bill: $data.draft)
            Section("Quién paga a quién") {
                if let problem = bill.problem { Text(problem) }
                else {
                    Settlement(bill: bill)
                    Button("Guardar en historial y terminar") {
                        data.archive()
                        saved = true
                        notice = ""
                    }
                }
            }
        }
        .navigationTitle("A Medias")
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: bill.names) { _, _ in
            saved = false
            let current = Set(bill.people)
            if !current.contains(bill.payer) { data.draft.payer = "" }
            data.draft.pendingNames = ""
        }
        .toolbar {
            Button("Borrar", role: .destructive) { reset = true }
        }
        .confirmationDialog("¿Descartar el borrador actual?", isPresented: $reset, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) { data.draft = Dinner(); notice = ""; saved = false }
        }
    }

    var batch: some View {
        Section("Reparto por números") {
            let count = bill.rows.filter { !$0.diners.isEmpty && $0.diners.isSubset(of: Set(bill.people)) }.count
            ProgressView("Asignados: \(count) de \(bill.rows.count)", value: Double(count), total: Double(bill.rows.count))
            TextField("Ejemplo: 1, 2, 4-6", text: $data.draft.pendingProducts)
            Members(people: bill.people, chosen: Binding(
                get: { Set(bill.pendingNames.split(separator: ",").map(String.init)) },
                set: { data.draft.pendingNames = $0.sorted().joined(separator: ",") }
            ))
            Button("Asignar estos números") { apply(false) }
            Button("Asignar los que quedan") { apply(true) }
            if !notice.isEmpty { Text(notice).font(.callout) }
        }
    }
    func apply(_ remaining: Bool) {
        notice = data.draft.assign(remaining: remaining) ? "Reparto actualizado." : "Revisa los números, los comensales y las líneas pendientes."
    }
}

struct Settlement: View {
    let bill: Dinner
    var body: some View {
        ForEach(bill.transfers, id: \.self) { Text($0) }
        ShareLink(item: bill.summary) { Label("Compartir resumen", systemImage: "square.and.arrow.up") }
    }
}

struct Saved: View {
    @Binding var data: LibraryData
    @Binding var tab: Int
    @State private var replacement: Dinner?
    var body: some View {
        List {
            Section("Grupos favoritos") {
                if data.groups.isEmpty { Text("Guarda un grupo desde Cuenta para volver a usarlo aquí.") }
                ForEach(data.groups) { group in
                    Button(group.name) { start(Dinner(names: group.members)) }
                }.onDelete { data.groups.remove(atOffsets: $0) }
            }
            Section("Historial") {
                if data.history.isEmpty { Text("Aquí aparecerán las cuentas que termines.") }
                ForEach(data.history) { meal in
                    NavigationLink {
                        List {
                            AmountCard(caption: meal.label, amount: money(meal.total, meal.code))
                            Text([meal.trip, meal.kind, meal.code].filter { !$0.isEmpty }.joined(separator: " · "))
                            if meal.tip > 0 { LabeledContent("Propina incluida", value: money(meal.tip, meal.code)) }
                            Settlement(bill: meal)
                            ForEach(meal.rows) { row in
                                Text(row.title + " · " + money(cents(row.price) ?? 0, meal.code))
                                Text(row.diners.sorted().joined(separator: ", ")).foregroundStyle(.secondary)
                            }
                            Button("Abrir una copia") { start(meal) }
                        }.navigationTitle("Detalle")
                    } label: {
                        VStack(alignment: .leading) {
                            Text(meal.label).font(.headline)
                            Text(meal.day.formatted(date: .abbreviated, time: .omitted) + " · " + money(meal.total, meal.code))
                        }
                    }
                }.onDelete { data.history.remove(atOffsets: $0) }
            }
            Section {
                Button("Volver a ver la bienvenida") { data.welcomed = false }
            }
            Section("Privacidad") {
                Text("Las cuentas y los grupos se guardan en el dispositivo. El lector procesa las fotos localmente. Desliza una fila a la izquierda para eliminarla. Al compartir, tú eliges la aplicación de destino.")
            }
        }
        .navigationTitle("Mis cuentas")
        .alert("¿Sustituir el borrador actual?", isPresented: Binding(get: { replacement != nil }, set: { if !$0 { replacement = nil } })) {
            Button("Cancelar", role: .cancel) { replacement = nil }
            Button("Sustituir", role: .destructive) {
                if let next = replacement { data.draft = next; tab = 0 }
                replacement = nil
            }
        }
    }
    func start(_ meal: Dinner) {
        var next = meal
        next.id = UUID()
        if data.draft == Dinner(id: data.draft.id, date: data.draft.date) { data.draft = next; tab = 0 }
        else { replacement = next }
    }
}
