//
//  LitmusTips.swift
//  The TipKit tips, for things a learner would not find or understand unaided. Each shows once: it goes when it is
//  closed or when the thing it points out has been done, and neither shows during the tour.
//

import SwiftUI
import TipKit

/// Home's first screen ends at the chapters, so the streaks and study activity below it can be missed. It goes for good
/// once the learner has scrolled far enough to see Study activity.
struct HomeScrollTip: Tip {
    var title: Text { Text("There's more below") }
    var message: Text? { Text("Scroll down to see your weekly streaks and study activity.") }
    var image: Image? { Image(systemName: "chevron.down.circle") }
}

/// Study activity looks like a picture, but every square opens that day. Shown once there is a day worth opening.
struct StudyCalendarTip: Tip {
    @Parameter static var hasStudied: Bool = false

    var title: Text { Text("Look back at any day") }
    var message: Text? { Text("Tap a square in Study activity to see what you studied that day.") }
    var image: Image? { Image(systemName: "calendar") }
    var rules: [Rule] { [#Rule(Self.$hasStudied) { $0 }] }
}

/// The gold words on a flashcard are the key terms, which is not said anywhere else.
struct KeyTermsTip: Tip {
    var title: Text { Text("Gold words are key terms") }
    var message: Text? { Text("Use them when you explain this topic in your own words.") }
    var image: Image? { Image(systemName: "highlighter") }
}

/// On a phone the review card is shorter than what it says, and nothing shows that it scrolls. Shown only while the text
/// is longer than the card, and it goes as soon as the card has been scrolled.
struct ReviewScrollTip: Tip {
    var title: Text { Text("Scroll for more") }
    var message: Text? { Text("Swipe up inside the card to read everything the review found.") }
    var image: Image? { Image(systemName: "hand.draw") }
}

/// On a phone the keyboard beside the microphone is a bare icon. This says what it is.
struct AnswerModeTip: Tip {
    var title: Text { Text(DeviceKind.canSketch ? "Speak, sketch or type" : "Speak or type") }
    var message: Text? {
        Text(DeviceKind.canSketch ? "Tap the microphone to speak your answer, the pencil to sketch it, or the keyboard to type it."
                                  : "Tap the microphone to speak your answer, or the keyboard to type it.")
    }
    var image: Image? { Image(systemName: "keyboard") }
}
