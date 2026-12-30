//
//  PencilTextExtractor.swift
//  Reads the words on a sketch page with on-device Vision text recognition.
//

import UIKit
import Vision

@MainActor
public enum PencilTextExtractor {

    /// Reads a page that is already dark ink on a light background (the PaperKit sketch renders its own).
    static func recogniseText(in page: CGImage) async -> String {
        await Task.detached(priority: .userInitiated) { recognise(page) }.value
    }

    nonisolated private static func recognise(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["en-US", "en-IN"]
        guard (try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])) != nil else { return "" }

        // Top line first, left to right within a line
        let observations = (request.results ?? []).sorted {
            abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.04
                ? $0.boundingBox.midY > $1.boundingBox.midY
                : $0.boundingBox.minX < $1.boundingBox.minX
        }
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
