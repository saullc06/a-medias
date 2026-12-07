import SwiftUI

enum Brand {
    static let pine = Color(red: 0.04, green: 0.25, blue: 0.20)
    static let lime = Color(red: 0.84, green: 0.96, blue: 0.62)
    static let orange = Color(red: 1, green: 0.53, blue: 0.14)
    static let accent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.84, green: 0.96, blue: 0.62, alpha: 1)
            : UIColor(red: 0.03, green: 0.40, blue: 0.30, alpha: 1)
    })
}

struct Welcome: View {
    let start: (Int) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image("BrandMark").resizable().scaledToFit().frame(width: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 23)).accessibilityHidden(true)
                Text("A Medias").font(.largeTitle.bold()).foregroundStyle(Brand.lime)
                Text("De una cena a un viaje.").font(.title.bold())
                Text("Anota lo que pagó cada persona y descubre cuánto tiene que devolver. Tus cuentas se guardan en este iPhone.")
                    .font(.body).lineSpacing(4)
                ForEach([0, 1, 3], id: \.self) { index in
                    Button { start(index) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: index == 0 ? "receipt" : index == 1 ? "divide.circle" : "suitcase")
                            Text(index == 0 ? "Repartir un ticket" : index == 1 ? "Dividir a partes iguales" : "Organizar un viaje")
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }
                        .padding(18).font(.headline).foregroundStyle(Brand.pine)
                        .background(index == 0 ? Brand.lime : Color.white, in: RoundedRectangle(cornerRadius: 20))
                    }
                }
            }.padding(26).frame(maxWidth: 540)
        }.frame(maxWidth: .infinity).background(Brand.pine.ignoresSafeArea()).foregroundStyle(.white)
    }
}

struct CurrencyPicker: View {
    @Binding var value: String?
    var body: some View {
        Picker("Moneda", selection: Binding(get: { value ?? "EUR" }, set: { value = $0 })) {
            ForEach(currencies, id: \.self) { code in
                Text(code + " · " + (Locale(identifier: "es_ES").localizedString(forCurrencyCode: code) ?? code)).tag(code)
            }
        }
    }
}

struct BillOptions: View {
    @Binding var bill: Dinner
    let trips: [String]
    var body: some View {
        Section {
            DisclosureGroup("Moneda, categoría y viaje") {
                CurrencyPicker(value: $bill.currency)
                Text("Elige la moneda del recibo. Cambiarla conserva las cifras.").font(.caption)
                Picker("Categoría", selection: Binding(get: { bill.kind }, set: { bill.category = $0 })) {
                    ForEach(["Comida","Transporte","Alojamiento","Ocio","Compras","Otros"], id: \.self) { Text($0).tag($0) }
                }
                DatePicker("Fecha", selection: Binding(get: { bill.day }, set: { bill.expenseDate = $0 }), displayedComponents: .date)
                TextField("Nombre del viaje (opcional)", text: Binding(get: { bill.journey ?? "" }, set: { bill.journey = $0 }))
                if !trips.isEmpty {
                    Menu("Elegir viaje guardado") {
                        ForEach(trips, id: \.self) { name in Button(name) { bill.journey = name } }
                        Button("Quitar del viaje") { bill.journey = nil }
                    }
                }
            }
            if !bill.trip.isEmpty { Label(bill.trip, systemImage: "suitcase.fill") }
        }
    }
}

struct TipOptions: View {
    @Binding var bill: Dinner
    var body: some View {
        Section {
            Picker("Propina", selection: Binding(get: { bill.tipRate ?? (bill.fixedTip == nil ? 0 : -1) }, set: { rate in
                bill.tipRate = rate < 0 ? nil : rate
                bill.fixedTip = rate < 0 ? "" : nil
            })) {
                Text("Sin propina").tag(0)
                ForEach([5,10,15,20], id: \.self) { Text("\($0) %").tag($0) }
                Text("Importe fijo").tag(-1)
            }
            if bill.fixedTip != nil {
                TextField("Importe de propina", text: Binding(get: { bill.fixedTip ?? "" }, set: { bill.fixedTip = $0 })).keyboardType(.decimalPad)
            }
            if bill.tip > 0 {
                LabeledContent("Antes de propina", value: money(bill.subtotal, bill.code))
                LabeledContent("Propina", value: money(bill.tip, bill.code))
                LabeledContent("Total", value: money(bill.total, bill.code)).bold()
                Text("La adelanta el pagador general y se divide entre todos.").font(.footnote)
            }
        }
    }
}

struct Statistics: View {
    let history: [Dinner]
    @State private var monthOnly = false
    var body: some View {
        List {
            Toggle("Solo este mes", isOn: $monthOnly)
            let records = history.filter { !monthOnly || Calendar.current.isDate($0.day, equalTo: Date(), toGranularity: .month) }
            if records.isEmpty { ContentUnavailableView("Sin gastos guardados", systemImage: "chart.bar", description: Text("Guarda una cuenta en el historial para ver el desglose.")) }
            ForEach(Report.grouped(records), id: \.code) { report in
                Section(report.code) {
                    AmountCard(caption: "Gasto del grupo", amount: money(report.total, report.code))
                    LabeledContent("Cuentas", value: String(report.bills.count))
                    LabeledContent("Propinas incluidas", value: money(report.tips, report.code))
                    let categories = report.categories
                    ForEach(categories.keys.sorted(), id: \.self) { name in
                        let amount = categories[name] ?? 0
                        VStack {
                            LabeledContent(name, value: money(amount, report.code))
                            ProgressView(value: Double(amount), total: Double(max(report.total,1))).tint(Brand.accent)
                        }.accessibilityElement(children: .combine)
                    }
                }
            }
        }.navigationTitle("Estadísticas")
    }
}

struct Reports: View {
    @Binding var data: LibraryData
    @Binding var tab: Int
    var body: some View {
        List {
            Section {
                Button { tab = 0 } label: { Label("Añadir gasto en Cuenta", systemImage: "plus.circle.fill") }
                Text("Abre Moneda, categoría y viaje. Escribe un nombre de viaje y guarda cada gasto en el historial. Usa el mismo apodo para cada persona durante todo el viaje.").font(.callout)
            }
            ForEach(data.trips, id: \.self) { name in
                NavigationLink {
                    TripDetail(name: name, reports: Report.grouped(data.history, trip: name))
                } label: {
                    Label(name, systemImage: "suitcase.fill")
                }
            }
        }.navigationTitle("Viajes")
    }
}

struct TripDetail: View {
    let name: String
    let reports: [Report]
    var body: some View {
        List {
            ForEach(reports, id: \.code) { report in
                Section(report.code) {
                    AmountCard(caption: name, amount: money(report.total, report.code))
                    ForEach(report.bills) { bill in
                        VStack(alignment: .leading) {
                            LabeledContent(bill.label, value: money(bill.total, report.code))
                            Text(bill.day.formatted(date: .abbreviated, time: .omitted) + " · " + bill.kind).font(.caption)
                        }
                    }
                    Text("Saldo del viaje").font(.headline)
                    ForEach(report.transfers, id: \.self) { Text($0) }
                }
            }
            let summary = reports.map { report in
                ([report.code + " · " + money(report.total, report.code)] + report.transfers).joined(separator: "\n")
            }.joined(separator: "\n\n")
            ShareLink(item: "A Medias · " + name + "\n" + summary) { Label("Compartir viaje", systemImage: "square.and.arrow.up") }
        }.navigationTitle(name)
    }
}
