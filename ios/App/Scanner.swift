import SwiftUI
import VisionKit
import Vision
import PhotosUI

enum Receipt {
    static func parse(_ lines: [String]) -> [Product] {
        var items: [Product] = []
        let pattern = #"^(.+?)\s+€?\s*(\d{1,8}[.,]\d{2})\s*€?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let nameRange = Range(match.range(at: 1), in: line),
                  let priceRange = Range(match.range(at: 2), in: line) else { continue }
            let name = String(line[nameRange])
            let omit = #"^(total|subtotal|sub total|base imponible|iva|impuesto|efectivo|tarjeta|cambio|importe total|a pagar|descuento|visa|mastercard)\b"#
            if name.lowercased().range(of: omit, options: .regularExpression) != nil || name.hasSuffix("-") { continue }
            let price = String(line[priceRange])
            if (cents(price) ?? 0) > 0 { items.append(Product(title: name, price: price)) }
        }
        return items
    }

    static func recognize(_ pages: [Data]) async throws -> [Product] {
        var items: [Product] = []
        for page in pages {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["es-ES","en-US","fr-FR"]
            request.usesLanguageCorrection = false
            guard let image = UIImage(data: page) else { throw CocoaError(.fileReadCorruptFile) }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let factor = min(1, 2400 / max(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
            let flat = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            guard let cg = flat.cgImage else { throw CocoaError(.fileReadCorruptFile) }
            try VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
            let words = (request.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }
            var rows: [[VNRecognizedTextObservation]] = []
            for word in words {
                if let anchor = rows.last?.first?.boundingBox,
                   abs(anchor.midY - word.boundingBox.midY) < max(anchor.height,word.boundingBox.height) * 0.52 {
                    rows[rows.count-1].append(word)
                } else { rows.append([word]) }
            }
            let lines = rows.map { row in
                row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
                    .compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            }
            items += parse(lines)
        }
        return items
    }
}

struct DocumentCamera: UIViewControllerRepresentable {
    let finish: ([Data]?) -> Void
    func makeCoordinator() -> Delegate { Delegate(finish) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    final class Delegate: NSObject, VNDocumentCameraViewControllerDelegate {
        let finish: ([Data]?) -> Void
        init(_ finish: @escaping ([Data]?) -> Void) { self.finish = finish }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { finish(nil) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { finish([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            finish((0..<scan.pageCount).compactMap { scan.imageOfPage(at: $0).jpegData(compressionQuality: 0.94) })
        }
    }
}

struct CaptureControls: View {
    @Binding var bill: Dinner
    @State private var camera = false
    @State private var photo: PhotosPickerItem?
    @State private var message = ""
    @State private var busy = false
    @State private var proposed: [Product] = []

    var body: some View {
        Section("Leer un ticket") {
            if VNDocumentCameraViewController.isSupported {
                Button { camera = true } label: { Label("Escanear ticket", systemImage: "doc.viewfinder") }
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Elegir foto", systemImage: "photo")
            }
            if busy { ProgressView("Leyendo en el iPhone…") }
            if !message.isEmpty { Text(message).font(.callout) }
        }
        .disabled(busy)
        .fullScreenCover(isPresented: $camera) {
            DocumentCamera { pages in
                camera = false
                if let pages { Task { await read(pages) } }
            }.ignoresSafeArea()
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            busy = true
            Task {
                let image = try? await item.loadTransferable(type: Data.self)
                photo = nil
                await read(image.map { [$0] } ?? [])
            }
        }
        .confirmationDialog("Añadir productos a la cuenta actual", isPresented: Binding(
            get: { !proposed.isEmpty }, set: { if !$0 { proposed = [] } }
        ), titleVisibility: .visible) {
            Button("Añadir \(proposed.count) productos") {
                bill.rows.append(contentsOf: proposed)
                message = "Revisa precios y total. Elige quién compartió cada producto."
                proposed = []
            }
            Button("Cancelar", role: .cancel) { proposed = [] }
        }
    }
    @MainActor private func read(_ pages: [Data]) async {
        busy = true
        defer { busy = false }
        let original = bill.id
        let result = (try? await Receipt.recognize(pages)) ?? []
        guard original == bill.id else { return }
        proposed = result
        message = result.isEmpty ? "No se han leído importes. Prueba con más luz o añade los productos a mano." : ""
    }
}
