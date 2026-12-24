import SwiftUI
import VermiculateCore

struct ContentView: View {
    @StateObject private var model: Model
    @State private var showDetail = false
    @AppStorage("showAdvanced") private var showAdvanced = false
    @State private var showHistory = false
    @State private var seriesBase: VermiculateRecipe?
    @FocusState private var typing: Bool

    @MainActor init(model: Model? = nil) {
        _model = StateObject(wrappedValue: model ?? Model())
    }

    var body: some View {
        HStack(spacing: 0) {
            preview
                .padding()
            Divider()
            controls
                .padding()
                .frame(width: 320)
        }
        .frame(minWidth: 760, minHeight: 520)
        .task { model.refresh() }
        .sheet(item: Binding(get: { seriesBase.map(SeriesRequest.init) }, set: { seriesBase = $0?.recipe })) { request in
            SeriesView(base: request.recipe, options: model.exportOptions)
        }
        .onChange(of: typing) { _, isTyping in
            if !isTyping {
                model.applySeedText()
                model.refresh()
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollView {
                settings.padding(.trailing, 2)
            }
            actions
        }
        .disabled(model.isWorking)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Picker("Style", selection: Binding(get: { model.presetName ?? "" },
                                                   set: { model.applyPreset(named: $0) })) {
                    Text("Personnalisé").tag("")
                    Divider()
                    ForEach(Preset.builtIn) { Text($0.name).tag($0.name) }
                    if !model.personalPresets.isEmpty {
                        Divider()
                        ForEach(model.personalPresets) { Text($0.name).tag($0.name) }
                    }
                }
                .help("Un point de départ : le code du motif ne change pas")
                Menu {
                    Button("Enregistrer le réglage actuel…") { model.saveCurrentAsPreset() }
                    Button("Renommer…") { model.renameCurrentPreset() }
                        .disabled(model.currentPersonalPreset == nil)
                    Button("Supprimer") { model.deleteCurrentPreset() }
                        .disabled(model.currentPersonalPreset == nil)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Préréglages personnels")
            }

            HStack {
                Picker("Format", selection: $model.formatName) {
                    ForEach(PaperSize.allCases.filter { $0 != .custom }) { Text($0.rawValue).tag($0.rawValue) }
                    if !model.personalFormats.isEmpty {
                        Divider()
                        ForEach(model.personalFormats) { Text($0.name).tag($0.name) }
                    }
                    Divider()
                    Text(PaperSize.custom.rawValue).tag(PaperSize.custom.rawValue)
                }
                Menu {
                    Button("Enregistrer ce format…") { model.saveCurrentFormat() }
                    Button("Renommer…") { model.renameCurrentFormat() }
                        .disabled(model.currentPersonalFormat == nil)
                    Button("Supprimer") { model.deleteCurrentFormat() }
                        .disabled(model.currentPersonalFormat == nil)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Formats personnels")
                Button {
                    model.swapOrientation()
                } label: {
                    Image(systemName: "rotate.right")
                }
                .help("Portrait / paysage")
            }

            Grid(alignment: .leading, verticalSpacing: 8) {
                dimension("Largeur", text: $model.width)
                dimension("Hauteur", text: $model.height)
            }

            slider("Densité", value: $model.spacing, range: 3...15, step: 0.5,
                   label: "\(model.spacing.formatted(.number.precision(.fractionLength(0...1)))) mm entre les vers")
            thickness

            toggle("Aperçu détail 10 cm", isOn: $showDetail)
            toggle("Motif répétable (tuile)", isOn: $model.tileable)
                .onChange(of: model.tileable) { model.refresh() }
            if model.tileable {
                toggle("Voir la répétition 2 × 2", isOn: $model.showRepeat)
            }

            Picker("Fichier", selection: $model.format) {
                ForEach(FileFormat.allCases) { Text($0.rawValue.uppercased()).tag($0) }
            }
            .pickerStyle(.segmented)
            if model.format == .png {
                Picker("Résolution", selection: $model.dpi) {
                    Text("150 dpi").tag(150)
                    Text("300 dpi").tag(300)
                }
                .pickerStyle(.segmented)
            }
            ink

            DisclosureGroup("Réglages avancés", isExpanded: $showAdvanced) {
                advanced.padding(.top, 8)
            }

            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

        }
    }

    private var thickness: some View {
        VStack(alignment: .leading, spacing: 12) {
            let gradient = model.gradient
            blackSlider(gradient == nil ? "Épaisseur" : gradient?.shape == .linear ? "Épaisseur au départ" : "Épaisseur au centre",
                        value: $model.black)
            if model.tileable {
                if model.gradientShape != nil {
                    Text("Une tuile répétable garde une épaisseur uniforme, pour se raccorder.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Remplissage")
                    Picker("Remplissage", selection: $model.gradientShape) {
                        Text("Uniforme").tag(ThicknessGradient.Shape?.none)
                        Text("Linéaire").tag(ThicknessGradient.Shape?.some(.linear))
                        Text("Radial").tag(ThicknessGradient.Shape?.some(.radial))
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .help("Épaisseur uniforme, ou en dégradé dans la page")
                    .onChange(of: model.gradientShape) { model.refresh() }
                }
            }
            if let gradient {
                blackSlider(gradient.shape == .linear ? "Épaisseur à l'arrivée" : "Épaisseur au bord", value: $model.gradientEnd)
                switch gradient.shape {
                case .linear:
                    slider("Direction", value: $model.gradientAngle, range: -180...180, step: 15,
                           label: "\(direction(model.gradientAngle)) \(Int(model.gradientAngle.rounded()))°")
                        .help("Comme dans Illustrator : 0° vers la droite, 90° vers le haut, -90° vers le bas")
                case .radial:
                    slider("Centre, depuis la gauche", value: $model.gradientX, range: 0...1, step: 0.05,
                           label: "\(Int((model.gradientX * 100).rounded())) %")
                    slider("Centre, depuis le haut", value: $model.gradientY, range: 0...1, step: 0.05,
                           label: "\(Int((model.gradientY * 100).rounded())) %")
                }
            }
            let shares = [model.black, gradient?.end ?? model.black]
            if shares.contains(where: { $0 < 0.295 || $0 > 0.705 }) {
                Text("Sous 30 % ou au-dessus de 70 % de noir, les traits les plus fins se coupent par endroits.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func blackSlider(_ title: String, value: Binding<Double>) -> some View {
        slider(title, value: value, range: Vermiculate.blackRange, step: 0.01,
               label: "\(Int((value.wrappedValue * 100).rounded())) % de noir")
    }

    /// La flèche la plus proche de l'angle.
    private func direction(_ angle: Double) -> String {
        let arrows = ["→", "↗", "↑", "↖", "←", "↙", "↓", "↘"]
        return arrows[(Int((angle / 45).rounded()) + 8) % 8]
    }

    /// Le code complet du motif : avec les réglages, il suffit à redessiner le même motif.
    private var seed: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Code du motif")
                Spacer()
                Button {
                    model.toggleFavourite()
                } label: {
                    Image(systemName: model.isFavourite ? "star.fill" : "star")
                        .foregroundStyle(model.isFavourite ? .yellow : .secondary)
                }
                .buttonStyle(.borderless)
                .help(model.isFavourite ? "Retirer des favoris" : "Garder ce motif en favori")
                Button {
                    showHistory.toggle()
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .buttonStyle(.borderless)
                .help("100 derniers codes de motif et favoris")
                .popover(isPresented: $showHistory, arrowEdge: .bottom) { historyList }
                Menu {
                    Button("Enregistrer les réglages et le code motif…") { model.saveSettingsFile() }
                    Button("Charger un fichier réglages et code motif…") { model.openRecipeFile() }
                    Divider()
                    Button("Copier le code du motif") { model.copyCode() }
                    Button("Coller un code ou des réglages") { model.pasteRecipe() }
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Enregistrer, charger, copier ou coller le code du motif")
            }
            TextField("Code du motif", text: $model.seedText)
                .labelsHidden()
                .font(.system(.callout, design: .monospaced))
                .focused($typing)
                .onSubmit { model.applySeedText() }
            Text("Tu peux le taper ou le coller. Avec les réglages, il redessine le même motif.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var historyList: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.history.entries.isEmpty {
                Text("Les 100 derniers codes de motif apparaissent ici ; l'étoile en garde un pour toujours.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(width: 260, alignment: .leading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(model.history.sorted) { entry in
                            historyRow(entry)
                        }
                    }
                }
                .frame(width: 300, height: min(CGFloat(model.history.entries.count) * 44 + 4, 320))
                Button("Vider les récents") { model.clearRecent() }
                    .disabled(!model.history.entries.contains { !$0.favourite })
            }
        }
        .padding(12)
    }

    private func historyRow(_ entry: SeedEntry) -> some View {
        let recipe = entry.recipe
        let size = "\(recipe.width.formatted()) × \(recipe.height.formatted()) mm"
        return HStack(spacing: 8) {
            Button {
                model.toggleFavourite(entry)
            } label: {
                Image(systemName: entry.favourite ? "star.fill" : "star")
                    .foregroundStyle(entry.favourite ? .yellow : .secondary)
            }
            .buttonStyle(.borderless)
            Button {
                model.restore(entry)
                showHistory = false
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(String(recipe.seed)).font(.system(.caption, design: .monospaced))
                    Text("\(size) · \(recipe.spacing.formatted()) mm · \(recipe.blackText)"
                         + (recipe.tileable ? " · tuile" : ""))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Revenir à ce motif, avec ses réglages")
            Button {
                model.forget(entry)
            } label: {
                Image(systemName: "xmark").foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Oublier ce motif")
        }
        .padding(.vertical, 3)
    }

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 12) {
            seed
            Divider()
            Grid(alignment: .leading) {
                dimension("Fond perdu", text: $model.bleed)
            }
            .disabled(model.tileable)
            if model.tileable {
                Text("Une tuile répétable n'a pas de fond perdu.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            toggle("Traits de coupe (PDF)", isOn: $model.cropMarks)
                .help("Autour de la page, hors du fond perdu : la page du PDF est agrandie. Absents de l'aperçu.")
            toggle("Inverser noir et blanc", isOn: $model.inverted)
                .onChange(of: model.inverted) { model.refresh() }
            toggle("Fond blanc dans le fichier", isOn: $model.whiteBackground)
            toggle("Écrire aussi un fichier réglages (.json) à côté", isOn: $model.writeRecipeFile)
            Divider()
            thinness
        }
    }

    private var thinness: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Signaler les épaisseurs sous :")
            Grid(alignment: .leading, verticalSpacing: 8) {
                dimension("Trait noir", text: $model.minimumBlack)
                dimension("Blanc", text: $model.minimumWhite)
            }
            if let warning = model.thinWarning {
                Text(warning.text).font(.callout).foregroundStyle(warning.isProblem ? Color.orange : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Vide : pas de vérification. Demande la valeur à ton imprimeur.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Un cercle autour de chaque zone trop fine : rouge pour le noir, bleu pour le blanc.
    /// Sa taille est fixe à l'écran, car la zone elle-même fait souvent moins d'un pixel.
    private func thinMarks(_ preview: Preview) -> some View {
        Canvas { context, size in
            let area = showDetail ? preview.detailArea : preview.pageArea
            let scale = size.width / area.width
            let copies = preview.tile == nil ? 1 : 2
            for spot in model.thinSpots {
                for n in 0..<copies * copies {
                    let x = spot.position.x + Double(n % copies) * (preview.tile?.width ?? 0)
                    let y = spot.position.y + Double(n / copies) * (preview.tile?.height ?? 0)
                    let center = CGPoint(x: (x - area.minX) * scale, y: (y - area.minY) * scale)
                    let circle = Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
                    context.stroke(circle, with: .color(.white), lineWidth: 4)
                    context.stroke(circle, with: .color(spot.isBlack ? .red : .blue), lineWidth: 2)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private var ink: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Encre", selection: $model.spotInk) {
                Text("Noir").tag(false)
                Text("Ton direct").tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: model.spotInk) { model.refresh() }
            if model.spotInk {
                HStack {
                    TextField("Nom de l'encre", text: $model.inkName, prompt: Text("Nom de l'encre"))
                        .labelsHidden()
                        .focused($typing)
                        .onSubmit { model.refresh() }
                    ColorPicker("Couleur d'aperçu", selection: Binding(
                        get: { color(model.ink) }, set: { model.inkColor = hex($0) }), supportsOpacity: false)
                        .labelsHidden()
                        .help("Couleur d'aperçu : elle ne change pas l'encre de l'imprimeur")
                }
                toggle("Surimpression", isOn: $model.inkOverprint)
                    .help("L'encre s'ajoute à ce qu'elle recouvre au lieu de le remplacer")
                Text(model.format == .pdf
                     ? "Le PDF contient une seule encre à ce nom."
                     : "Le ton direct n'existe que dans le PDF : choisis ce format pour l'impression. Ici, le motif sera noir.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func color(_ ink: SpotInk?) -> Color {
        let rgb = ink?.rgb ?? [0, 0, 0]
        return Color(.sRGB, red: rgb[0], green: rgb[1], blue: rgb[2])
    }

    private func hex(_ color: Color) -> String {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return "#000000" }
        let parts = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return "#" + parts.map { String(format: "%02X", $0) }.joined()
    }

    private func toggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }

    private var actions: some View {
        VStack(spacing: 8) {
            Button {
                seriesBase = model.recipe
            } label: {
                Label("Série de variations…", systemImage: "square.grid.3x3").frame(maxWidth: .infinity)
            }
            .disabled(model.recipe == nil)
            .help("Plusieurs motifs liés au motif actuel")
            Button {
                model.copyPattern()
            } label: {
                Label(model.justCopied ? "Motif copié" : "Copier le motif",
                      systemImage: model.justCopied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
            }
            .disabled(model.recipe == nil)
            .help("Copie le motif en PDF, à coller dans Illustrator ou InDesign (⌘C)")
            HStack {
                Button {
                    model.random()
                } label: {
                    Label("Aléatoire", systemImage: "dice").frame(maxWidth: .infinity)
                }
                .keyboardShortcut("r")
                .help("Nouveau motif (⌘R)")

                Button {
                    model.save()
                } label: {
                    Label("Enregistrer", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .keyboardShortcut("s")
                .buttonStyle(.borderedProminent)
                .help("Enregistrer le fichier (⌘S)")
            }
        }
        .controlSize(.large)
    }

    private var preview: some View {
        ZStack {
            if let preview = model.preview {
                Image(nsImage: showDetail ? preview.detail : preview.page)
                    .resizable()
                    .scaledToFit()
                    .overlay {
                        // En mode « écran », le noir prend la couleur de l'encre et le blanc reste blanc.
                        if model.format == .pdf, let ink = model.ink {
                            color(ink).blendMode(.screen).allowsHitTesting(false)
                        }
                    }
                    .overlay { thinMarks(preview) }
                    .overlay {
                        PatternDragArea(export: { model.currentExport }, canCopy: { model.recipe != nil }, copy: { model.copyPattern() },
                                        dropped: { model.remember() }, thumbnail: preview.page)
                    }
                    .help("Glisse le motif vers Illustrator, InDesign ou le Finder, au format choisi."
                          + (model.format == .svg ? " Illustrator ouvre un SVG à part : choisis PDF pour le poser dans ton document." : ""))
                    .border(.gray.opacity(0.4))
            }
            if model.isWorking {
                ProgressView("Calcul…")
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func dimension(_ title: String, text: Binding<String>) -> some View {
        GridRow {
            Text(title)
            TextField(title, text: text)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .focused($typing)
                .onSubmit { model.refresh() }
            Text("mm").foregroundStyle(.secondary)
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                        step: Double, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(label).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range) { editing in
                if !editing {
                    value.wrappedValue = (value.wrappedValue / step).rounded() * step
                    model.refresh()
                }
            }
        }
    }
}

private struct SeriesRequest: Identifiable {
    let recipe: VermiculateRecipe
    var id: UInt64 { recipe.seed }
}
