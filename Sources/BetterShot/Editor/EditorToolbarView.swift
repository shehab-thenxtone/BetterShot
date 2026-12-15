import AppKit
import BetterShotAnnotations
import BetterShotCore
import SwiftUI

/// What the toolbar's buttons ask the window to do; the window owns panels and capture.
struct EditorActions {
    let saveAs: @MainActor () -> Void
    let copy: @MainActor () -> Void
    let done: @MainActor () -> Void
    let mergeImport: @MainActor () -> Void
    let mergeCapture: @MainActor (CaptureMode) -> Void
}

/// Layout mirrors docs/reference/editor-toolbar.png: crop and merge, the drawing tools, style controls,
/// then Save as… and Done. Crop mode swaps the middle for ratio and apply controls.
struct EditorToolbarView: View {
    let model: EditorModel
    let actions: EditorActions

    var body: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 64, height: 1) // room for the window's traffic lights

            if let crop = model.crop {
                cropControls(crop)
            } else {
                editingControls
            }

            Spacer(minLength: 12)

            Button("Copy") { actions.copy() }
                .help("Copy the image to the clipboard (⌘C)")
            Button("Save as…") { actions.saveAs() }
            Button("Done") { actions.done() }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .background(WindowDragArea())
        .background(.bar)
    }

    // MARK: Editing

    private var editingControls: some View {
        HStack(spacing: 10) {
            iconButton("crop", label: "Crop") { model.beginCrop() }

            Menu {
                Button("Import Image…") { actions.mergeImport() }
                Divider()
                Button("Capture Area…") { actions.mergeCapture(.area) }
                Button("Capture Window…") { actions.mergeCapture(.window) }
                Button("Capture Fullscreen…") { actions.mergeCapture(.fullscreen) }
            } label: {
                Image(systemName: "photo.badge.plus")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 30)
            .help("Add another image to the canvas")
            .accessibilityLabel("Add image")

            Divider().frame(height: 22)

            HStack(spacing: 2) {
                ForEach(AnnotationTool.allCases, id: \.self) { toolButton($0) }
            }

            Divider().frame(height: 22)

            // Highlighters get a separate opacity control; the picker keeps whatever opacity they have, so choosing
            // a colour can never turn a see-through highlight solid.
            ColorPicker("Colour", selection: colorBinding, supportsOpacity: !model.showsOpacityControl)
                .labelsHidden()
                .help("Colour")

            if model.showsOpacityControl {
                opacityMenu
            }

            if model.showsTextControls {
                textControls
            } else {
                lineStyleControls
            }
        }
    }

    private var lineStyleControls: some View {
        HStack(spacing: 10) {
            Menu {
                Picker("Line weight", selection: weightBinding) {
                    ForEach(AnnotationStyle.LineWeight.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
            } label: {
                Image(systemName: "lineweight")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 30)
            .help("Line weight")
            .accessibilityLabel("Line weight")

            Menu {
                Picker("Arrow style", selection: arrowBinding) {
                    ForEach(AnnotationStyle.ArrowStyle.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } label: {
                Image(systemName: "arrow.up.right")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 30)
            .disabled(!usesArrowStyle)
            .help("Arrow style")
            .accessibilityLabel("Arrow style")
        }
    }

    // MARK: Opacity

    private static let opacityChoices: [Double] = [0.2, 0.3, 0.4, 0.5, 0.6, 0.75, 1]

    private var opacityMenu: some View {
        Menu {
            Picker("Opacity", selection: opacityBinding) {
                ForEach(Self.opacityChoices, id: \.self) { Text("\(Int(($0 * 100).rounded()))%").tag($0) }
            }
        } label: {
            Text("\(Int((model.currentStyle.color.alpha * 100).rounded()))%")
                .monospacedDigit()
                .frame(minWidth: 34)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Opacity")
        .accessibilityLabel("Opacity")
    }

    /// The nearest preset, so a value set some other way (an older saved colour) still shows as selected.
    private var opacityBinding: Binding<Double> {
        Binding(
            get: { Self.opacityChoices.min { abs($0 - model.currentStyle.color.alpha) < abs($1 - model.currentStyle.color.alpha) } ?? 0.5 },
            set: { model.setOpacity($0) }
        )
    }

    // MARK: Text font

    private var textControls: some View {
        HStack(spacing: 6) {
            Menu {
                Picker("Font", selection: familyBinding) {
                    ForEach(FontCatalog.families, id: \.self) { Text($0).tag($0) }
                }
            } label: {
                Text(FontCatalog.family(of: model.textFont.name))
                    .lineLimit(1)
                    .frame(width: 118, alignment: .leading)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize()
            .help("Font")
            .accessibilityLabel("Font")

            TextField("Size", value: sizeBinding, format: .number.precision(.fractionLength(0)))
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 46)
                .onSubmit { model.focusCanvas?() }
                .help("Font size")
                .accessibilityLabel("Font size")
            Stepper("Font size", value: sizeBinding, in: FontCatalog.sizeRange, step: 1)
                .labelsHidden()

            styleToggle("bold", label: "Bold", isOn: boldBinding)
            styleToggle("italic", label: "Italic", isOn: italicBinding)
        }
    }

    private func styleToggle(_ symbol: String, label: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            Image(systemName: symbol)
                .frame(width: 26, height: 24)
                .background(isOn.wrappedValue ? Color.accentColor.opacity(0.28) : .clear, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }

    private var familyBinding: Binding<String> {
        Binding(
            get: { FontCatalog.family(of: model.textFont.name) },
            set: { family in model.setTextFont(name: FontCatalog.fontName(inFamily: family, keepingStyleOf: model.textFont.name)) }
        )
    }

    private var sizeBinding: Binding<Double> {
        Binding(
            get: { Double(model.textFont.size) },
            set: { size in model.setTextFont(size: CGFloat(min(max(size, FontCatalog.sizeRange.lowerBound), FontCatalog.sizeRange.upperBound))) }
        )
    }

    private var boldBinding: Binding<Bool> {
        Binding(
            get: { FontCatalog.isBold(model.textFont.name) },
            set: { model.setTextFont(name: FontCatalog.settingBold(model.textFont.name, to: $0)) }
        )
    }

    private var italicBinding: Binding<Bool> {
        Binding(
            get: { FontCatalog.isItalic(model.textFont.name) },
            set: { model.setTextFont(name: FontCatalog.settingItalic(model.textFont.name, to: $0)) }
        )
    }

    private func toolButton(_ tool: AnnotationTool) -> some View {
        let isActive = model.tool == tool
        return Button { model.setTool(tool) } label: {
            Image(systemName: tool.symbolName)
                .frame(width: 28, height: 26)
                .background(isActive ? Color.accentColor.opacity(0.28) : .clear, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help("\(tool.title) (\(tool.defaultKey.uppercased()))")
        .accessibilityLabel(tool.title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 28, height: 26)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    // MARK: Crop

    private func cropControls(_ crop: CropSession) -> some View {
        HStack(spacing: 10) {
            Button("Cancel") { model.cancelCrop() }
            Picker("Ratio", selection: Binding(get: { crop.ratio }, set: { model.setCropRatio($0) })) {
                ForEach(CropRatio.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 230)
            .help("Crop proportions")
            Button("Apply Crop") { model.applyCrop() }
                .buttonStyle(.borderedProminent)
        }
    }

    // MARK: Style bindings

    private var usesArrowStyle: Bool {
        if case .arrow = model.selectedAnnotation?.kind { return true }
        return model.tool == .arrow
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: { Color(nsColor: model.currentStyle.color.nsColor) },
            set: { newColor in
                let picked = AnnotationColor(nsColor: NSColor(newColor))
                let keepsOpacity = model.showsOpacityControl
                model.applyStyle { style in
                    style.updating(color: keepsOpacity ? picked.withAlpha(style.color.alpha) : picked)
                }
            }
        )
    }

    private var weightBinding: Binding<AnnotationStyle.LineWeight> {
        Binding(get: { model.currentStyle.lineWeight }, set: { weight in model.applyStyle { $0.updating(lineWeight: weight) } })
    }

    private var arrowBinding: Binding<AnnotationStyle.ArrowStyle> {
        Binding(get: { model.currentStyle.arrowStyle }, set: { style in model.applyStyle { $0.updating(arrowStyle: style) } })
    }
}

// MARK: Presentation helpers

extension AnnotationTool {
    var title: String {
        switch self {
        case .select: "Select"
        case .rectangle: "Rectangle"
        case .filledRectangle: "Filled rectangle"
        case .ellipse: "Ellipse"
        case .line: "Line"
        case .arrow: "Arrow"
        case .text: "Text"
        case .pixelate: "Pixelate"
        case .stepCounter: "Step counter"
        case .marker: "Marker"
        case .pen: "Pen"
        case .textHighlighter: "Text highlighter"
        }
    }

    var symbolName: String {
        switch self {
        case .select: "cursorarrow"
        case .rectangle: "rectangle"
        case .filledRectangle: "rectangle.fill"
        case .ellipse: "circle"
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .text: "textformat"
        case .pixelate: "square.grid.3x3.fill"
        case .stepCounter: "1.circle.fill"
        case .marker: "paintbrush.pointed"
        case .pen: "pencil.tip"
        case .textHighlighter: "highlighter"
        }
    }
}

private extension AnnotationStyle.ArrowStyle {
    var label: String {
        switch self {
        case .solid: "Solid head"
        case .open: "Open head"
        }
    }
}

private extension AnnotationColor {
    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }

    init(nsColor: NSColor) {
        let converted = nsColor.usingColorSpace(.sRGB) ?? .black
        self.init(red: converted.redComponent, green: converted.greenComponent, blue: converted.blueComponent, alpha: converted.alphaComponent)
    }
}
