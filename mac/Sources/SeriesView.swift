import SwiftUI
import VermiculateCore

/// Fenêtre de série : on choisit ce qui varie, on calcule, puis on exporte.
struct SeriesView: View {
    @StateObject private var series: SeriesModel
    @Environment(\.dismiss) private var dismiss

    init(base: VermiculateRecipe, options: ExportOptions) {
        _series = StateObject(wrappedValue: SeriesModel(base: base, options: options))
    }

    var body: some View {
        VStack(spacing: 0) {
            controls.padding()
            Divider()
            grid
            Divider()
            footer.padding()
        }
        .frame(minWidth: 760, idealWidth: 900, minHeight: 560, idealHeight: 680)
        .onDisappear { series.cancel() }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                Picker("Ce qui varie", selection: $series.mode) {
                    ForEach(SeriesMode.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 360)
                Stepper("\(series.count) motifs", value: $series.count, in: 2...24)
                Spacer()
                if series.isGenerating {
                    Button("Annuler") { series.cancel() }
                } else {
                    Button("Générer") { series.generate() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(series.isBusy)
                }
            }
            Text(series.mode.explanation).font(.callout).foregroundStyle(.secondary)
        }
        .disabled(series.isExporting)
    }

    private var grid: some View {
        ScrollView {
            if series.items.isEmpty && !series.isGenerating {
                Text("Choisis ce qui varie, puis « Générer ».")
                    .foregroundStyle(.secondary).padding(40)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 14)], spacing: 14) {
                ForEach(series.items) { item in
                    VStack(spacing: 4) {
                        Image(nsImage: item.thumbnail)
                            .resizable().scaledToFit()
                            .border(.gray.opacity(0.4))
                        Text(caption(item.recipe, number: item.number))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
        }
    }

    private func caption(_ recipe: VermiculateRecipe, number: Int) -> String {
        let seed = String(recipe.seed)
        let tail = seed.count > 6 ? "…" + seed.suffix(6) : seed
        switch series.mode {
        case .black: return "\(number) · \(Int((recipe.black * 100).rounded())) % de noir"
        case .spacing: return "\(number) · \(recipe.spacing.formatted(.number.precision(.fractionLength(0...1)))) mm"
        case .seeds, .tiles: return "\(number) · graine \(tail)"
        }
    }

    private var footer: some View {
        HStack {
            if series.isBusy {
                ProgressView(value: Double(series.progress), total: Double(max(series.total, 1)))
                    .frame(width: 160)
                Text("\(series.progress) / \(series.total)").foregroundStyle(.secondary)
            }
            if let message = series.message {
                Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Fermer") { dismiss() }
            Button("Exporter dans un dossier…") { series.exportAll() }
                .buttonStyle(.borderedProminent)
                .disabled(series.items.isEmpty || series.isBusy)
                .help("Un fichier par motif, avec la recette dans le nom et dans le fichier")
        }
    }
}
