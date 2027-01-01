//
//  ChapterCoverArt.swift
//  A chapter's square cover tile: its picture, number and topic count. Home's shelf and the Timer's topic sheet draw
//  the same one.
//

import SwiftUI

struct ChapterCoverArt: View {
    let chapterName: String
    let number: Int
    let topicCount: Int
    /// The cover's asset name; nil draws a plain book
    let cover: String?
    let side: CGFloat
    /// How large one designed point is on this tile: the labels and padding follow it
    let unit: CGFloat
    /// A phone's tiles are smaller than the "Chapter N" pill in their cover art, so the labels are a little smaller there
    /// and keep clear of it
    let compact: Bool

    static func shape(side: CGFloat) -> RoundedRectangle {
        // Inner Apple TV–style continuous squircle, from the rendered tile size
        RoundedRectangle(cornerRadius: side * 0.125, style: .continuous)
    }

    var body: some View {
        let titled = DeckChapter.coverHasTitle(chapterName)
        let shape = Self.shape(side: side)
        ZStack(alignment: .bottomLeading) {
            if let cover, titled {
                ChapterCoverFill(name: cover)
            } else if let cover {
                // A textbook diagram, shown whole on a light page
                Color(red: 238/255, green: 242/255, blue: 250/255)
                Image(cover).resizable().scaledToFit().padding(20 * unit).padding(.bottom, 40 * unit)
            } else {
                LinearGradient(colors: [Color(red: 70/255, green: 24/255, blue: 30/255), Color(red: 18/255, green: 18/255, blue: 24/255)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 70 * unit))
                    .foregroundStyle(.white.opacity(0.18))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, 30 * unit)
            }
            // A soft shade behind the chapter number and topic count, so they read on any picture
            LinearGradient(colors: [.black.opacity(0.5), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.28))
            if !titled {
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                Text(chapterName)
                    .scaledFont(size: 22 * unit, weight: .semibold)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding((compact ? 14 : 12) * unit)
            }
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(alignment: .top) {
            HStack {
                Text(String(format: "CH %02d", number))
                Spacer()
                Text("\(topicCount) Topics")
            }
            // These sit on the cover art, either side of its "Chapter N" pill, so they grow only as far as that allows. The
            // whole count is also in the tile's VoiceOver label
            .scaledFont(size: (compact ? 12 : 14) * unit, weight: .medium, maxScale: 1.0)
            .foregroundStyle(.white)
            .padding((compact ? 14 : 12) * unit)
            .shadow(color: .black.opacity(0.6), radius: 4)
        }
        .overlay(shape.stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}

/// A chapter's cover filling its card. The Class 6 to 8 covers have a thin dark frame with white corners drawn into the picture,
/// which showed around the card; drawn slightly larger, the frame falls outside the card's own edge.
struct ChapterCoverFill: View {
    let name: String
    private var framed: Bool { ["cover_c6_", "cover_c7_", "cover_c8_"].contains { name.hasPrefix($0) } }

    var body: some View {
        Image(name).resizable().scaledToFill().scaleEffect(framed ? 1.04 : 1)
    }
}
