//
//  SketchBoard.swift
//  The page behind Sketch mode. On iPadOS 26 and later it is PaperKit: handwriting and drawing, plus shapes, arrows and
//  text boxes from the + button in the tool picker, for labelled diagrams. Earlier systems keep the PencilKit canvas.
//  Either way the answer is read on the device from what is on the page.
//

import Combine
import CoreImage
import PaperKit
import PencilKit
import SwiftUI
import UIKit

/// Holds the sketch while the learner moves between ways of answering, and hands its words to the grader.
@MainActor
final class SketchBoard: ObservableObject {
    /// The canvas used before iPadOS 26
    let pencilCanvas = PKCanvasView()
    /// Called whenever something on the page changes
    var onChange: (() -> Void)?

    private var paperStorage: AnyObject?

    @available(iOS 26.0, *)
    var paper: PaperSketch {
        if let existing = paperStorage as? PaperSketch { return existing }
        let sketch = PaperSketch()
        sketch.onChange = { [weak self] in self?.onChange?() }
        paperStorage = sketch
        return sketch
    }

    var isEmpty: Bool {
        if #available(iOS 26.0, *) { return paper.isEmpty }
        return pencilCanvas.drawing.bounds.isEmpty
    }

    func clear() {
        if #available(iOS 26.0, *) { paper.clear() } else { pencilCanvas.drawing = PKDrawing() }
    }

    /// The words on the page, handwritten or typed. "" when there is nothing legible.
    func recognisedText() async -> String {
        if #available(iOS 26.0, *) { return await paper.recognisedText() }
        return await PencilTextExtractor.extractText(from: pencilCanvas)
    }
}

/// One PaperKit page with its tool picker and its insert menu.
@available(iOS 26.0, *)
@MainActor
final class PaperSketch: NSObject, PaperMarkupViewController.Delegate {
    /// Large enough to scroll about on, as the earlier canvas was
    private static let page = CGRect(x: 0, y: 0, width: 3000, height: 3000)

    /// Shapes, arrows, text and ink are what an explanation needs; photos, stickers, links and loupes are left out
    private static var features: FeatureSet {
        var features = FeatureSet.latest
        for unused in [FeatureSet.Feature.images, .stickers, .links, .loupes] { features.remove(unused) }
        return features
    }

    let controller: PaperMarkupViewController
    let toolPicker = PKToolPicker()
    var onChange: (() -> Void)?
    var hasCentred = false
    /// The stroke recogniser (iPadOS 27), kept for as long as the sketch is
    private var strokeRecogniser: AnyObject?

    override init() {
        controller = PaperMarkupViewController(markup: PaperMarkup(bounds: Self.page), supportedFeatureSet: Self.features)
        super.init()
        controller.delegate = self
        controller.overrideUserInterfaceStyle = .dark
        controller.zoomRange = 0.4...4
        controller.view.backgroundColor = .clear
        controller.contentView = Self.dotPage()

        toolPicker.overrideUserInterfaceStyle = .dark
        toolPicker.colorUserInterfaceStyle = .dark
        toolPicker.addObserver(controller)
        toolPicker.accessoryItem = UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in self?.showInsertMenu() })
        toolPicker.accessoryItem?.accessibilityLabel = "Add shape or text"
        controller.pencilKitResponderState.activeToolPicker = toolPicker
    }

    private static func dotPage() -> UIView {
        let spacing: CGFloat = 28
        let tile = UIGraphicsImageRenderer(size: CGSize(width: spacing, height: spacing)).image { context in
            UIColor(white: 1, alpha: 0.16).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: spacing / 2 - 1.2, y: spacing / 2 - 1.2, width: 2.4, height: 2.4))
        }
        let view = UIView(frame: page)
        view.backgroundColor = UIColor(patternImage: tile)
        return view
    }

    private func showInsertMenu() {
        let menu = MarkupEditViewController(supportedFeatureSet: Self.features)
        menu.delegate = controller
        menu.overrideUserInterfaceStyle = .dark
        menu.modalPresentationStyle = .popover
        menu.popoverPresentationController?.sourceItem = toolPicker.accessoryItem
        controller.present(menu, animated: true)
    }

    func setToolsVisible(_ visible: Bool) {
        controller.pencilKitResponderState.toolPickerVisibility = visible ? .visible : .hidden
        if visible { controller.becomeFirstResponder() } else { controller.resignFirstResponder() }
    }

    var isEmpty: Bool {
        guard let frame = controller.markup?.contentsRenderFrame else { return true }
        return frame.isNull || frame.isEmpty
    }

    func clear() {
        controller.markup = PaperMarkup(bounds: Self.page)
        hasCentred = false
    }

    func paperMarkupViewControllerDidChangeMarkup(_ paperMarkupViewController: PaperMarkupViewController) {
        onChange?()
    }

    /// The handwriting on a page that holds nothing but ink, read from its strokes. nil when the page has anything else on it.
    @available(iOS 27.0, *)
    private func strokeText(in markup: PaperMarkup) async -> String? {
        let strokes = markup.subelements.strokes
        guard !strokes.isEmpty, markup.subelements.ids.count == strokes.count else { return nil }
        let recogniser: PKStrokeRecognizer
        if let existing = strokeRecogniser as? PKStrokeRecognizer { recogniser = existing } else {
            recogniser = PKStrokeRecognizer(preferredLanguages: [Locale.Language(identifier: "en")])
            strokeRecogniser = recogniser
        }
        // Fresh strokes of the same ink and path: the ones PaperKit hands out cannot be placed in a drawing as they are
        let copies = strokes.map { PKStroke(ink: $0.ink, path: $0.path, transform: $0.transform, mask: $0.mask) }
        await recogniser.updateDrawing(PKDrawing(strokes: copies))
        return await recogniser.recognizedText()?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The page is drawn as it looks (light ink on black), then inverted to the dark-on-white that text recognition reads.
    /// Reading the picture, not the stored objects, takes handwriting and text boxes alike, in the order they sit on the page.
    func recognisedText() async -> String {
        guard let markup = controller.markup, !isEmpty else { return "" }
        // iPadOS 27 and later: a page of handwriting alone is read from its strokes by PencilKit's own recogniser, which
        // knows the order and direction of every stroke. Anything else on the page (text boxes, shapes) or a result that
        // comes back empty goes the way it always has, through the picture and Vision.
        if #available(iOS 27.0, *), let words = await strokeText(in: markup), !words.isEmpty { return words }
        let area = markup.contentsRenderFrame.insetBy(dx: -48, dy: -48)
        // About 2000 pixels on the long side
        let scale = min(4, max(1, 2000 / max(area.width, area.height)))
        let width = Int(area.width * scale), height = Int(area.height * scale)
        guard width > 8, height > 8,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return "" }
        context.setFillColor(UIColor.black.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // PaperKit draws with the origin at the top left
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        await markup.draw(in: context, frame: markup.bounds, options: RenderingOptions(darkUserInterfaceStyle: true))
        guard let drawn = context.makeImage() else { return "" }
        let inverted = CIImage(cgImage: drawn).applyingFilter("CIColorInvert")
        guard let page = CIContext().createCGImage(inverted, from: inverted.extent) else { return "" }
        return await PencilTextExtractor.recogniseText(in: page)
    }
}

/// The PaperKit page in SwiftUI. The controller belongs to the board, so the sketch stays when the view is rebuilt.
@available(iOS 26.0, *)
struct PaperSketchView: UIViewControllerRepresentable {
    let sketch: PaperSketch

    func makeUIViewController(context: Context) -> PaperMarkupViewController {
        sketch.controller
    }

    func updateUIViewController(_ controller: PaperMarkupViewController, context: Context) {
        // First-responder and geometry changes run after SwiftUI's update pass, as for the PencilKit canvas
        DispatchQueue.main.async { [weak sketch] in
            guard let sketch, controller.view.window != nil else { return }
            sketch.setToolsVisible(true)
            let size = controller.view.bounds.size
            if !sketch.hasCentred, size.width > 0, let page = controller.markup?.bounds {
                sketch.hasCentred = true
                controller.setContentVisibleFrame(CGRect(x: page.midX - size.width / 2, y: page.midY - size.height / 2,
                                                         width: size.width, height: size.height), animated: false)
            }
        }
    }

    static func dismantleUIViewController(_ controller: PaperMarkupViewController, coordinator: ()) {
        controller.pencilKitResponderState.toolPickerVisibility = .hidden
        controller.resignFirstResponder()
    }
}
