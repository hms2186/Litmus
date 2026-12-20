//
//  TopicPickerSheet.swift
//  A chapter's topics in a sheet, with a search field that also takes voice. Two ways of choosing:
//  - from Home, one tap on a topic chooses it and moves on, so it is plain that only one can be picked;
//  - from the Timer's "Change", the chosen topic is marked, and the tick at the top right confirms the new one.
//  The Timer's chapter chooser is already a sheet, so it pushes these topics instead, with the system's back chevron.
//

import SwiftUI

struct TopicPickerSheet: View {
    enum Style {
        case tapToContinue
        case confirm
    }

    struct Item: Identifiable, Hashable {
        let id: String
        let title: String
    }

    let chapterName: String
    let items: [Item]
    let style: Style
    /// The topic chosen now, marked in the confirm style
    var currentID: String = ""
    /// Pushed onto another sheet's navigation stack: the back chevron leads out, so there is no stack or close button here
    var isPushed = false
    var onChoose: (String) -> Void
    var onClose: () -> Void

    @Environment(\.appReduceMotion) private var reduceMotion
    @StateObject private var voiceSearch = LiveSpeechRecorder()
    @State private var search = ""
    @State private var pickedID: String?

    private var matches: [Item] { items.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) } }
    private var picked: String { pickedID ?? currentID }

    var body: some View {
        Group {
            if isPushed {
                topics
            } else {
                NavigationStack { topics }
                    .preferredColorScheme(.dark)
            }
        }
        .tint(.white)
        .onDisappear { voiceSearch.stopRecording() }
    }

    private var topics: some View {
        VStack(spacing: 0) {
            // The tour is behind this sheet, so the next thing to do is said here: in a place of its own above the list,
            // where no row can show through it
            if CoachDemo.isRunning { tourHint }
            List {
                ForEach(matches) { item in row(item) }
                if matches.isEmpty {
                    Text("No topics match \u{201C}\(search)\u{201D}")
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .top, spacing: 0) {
                SheetSearchField(prompt: "Choose a topic", search: $search, voiceSearch: voiceSearch)
            }
        }
        .navigationTitle(chapterName)
        .navigationBarTitleDisplayMode(.inline)
        .containerBackground(for: .navigation) { AppBackground(showsLaunchBackdrop: false) }
        .toolbar {
            if !isPushed {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { onClose() } label: { Image(systemName: "xmark") }
                        .tint(.white)
                        .accessibilityLabel("Close")
                }
            }
            if style == .confirm {
                ToolbarItem(placement: .confirmationAction) {
                    // Not the system confirm role, which takes the app's tab bar accent
                    Button { onChoose(picked) } label: { Image(systemName: "checkmark").fontWeight(.semibold) }
                        .litmusProminentGlassButton()
                        .buttonBorderShape(.circle)
                        .tint(AppTheme.accent)
                        .disabled(picked.isEmpty)
                        .accessibilityLabel("Done")
                }
            }
        }
    }

    private func row(_ item: Item) -> some View {
        let marked = style == .confirm && item.id == picked
        return Button {
            if style == .confirm {
                withAnimation(.smooth(duration: 0.2)) { pickedID = item.id }
            } else {
                onChoose(item.id)
            }
        } label: {
            HStack(spacing: 14) {
                if style == .confirm {
                    Image(systemName: marked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24))
                        .foregroundStyle(marked ? AppTheme.accent : Color.white.opacity(0.35))
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(item.title)
                    .scaledFont(size: 19)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if style == .tapToContinue {
                    // The system's "this takes you onward" mark
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(marked ? .isSelected : [])
    }

    /// Drawn like the tour's guide bar: the same hand, the same yellow outline.
    private var tourHint: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(AppTheme.typographyYellow)
                .accessibilityHidden(true)
            Text(style == .tapToContinue ? "Step 2 of 2: tap one topic" : "Tap a topic, then tap the tick")
                .scaledFont(size: 17, weight: .semibold)
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(AppTheme.typographyYellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(AppTheme.typographyYellow, lineWidth: 2))
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The search field of the topic sheets: type, or tap the mic and say the topic.
struct SheetSearchField: View {
    let prompt: String
    @Binding var search: String
    @ObservedObject var voiceSearch: LiveSpeechRecorder
    @Environment(\.appReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.6))
            TextField(prompt, text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(false)
                .submitLabel(.search)
                .foregroundStyle(.white)
            if !search.isEmpty {
                Button {
                    withAnimation(reduceMotion ? nil : AppMotionSystem.snappy) { search = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel("Clear search")
            }
            Button {
                voiceSearch.toggleRecording { text in search = text }
            } label: {
                Image(systemName: voiceSearch.isRecording ? "mic.fill" : "mic")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(voiceSearch.isRecording ? Color.red : .white.opacity(0.8))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.pulse, isActive: voiceSearch.isRecording && !reduceMotion)
                    // At least 44 pt to hit (HIG, Buttons); the symbol itself stays the same size
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(voiceSearch.isRecording ? "Stop voice search" : "Search by voice")
        }
        .animation(reduceMotion ? nil : AppMotionSystem.snappy, value: search.isEmpty)
        .padding(.horizontal, 16)
        .frame(height: 44)
        .litmusGlass(in: Capsule())
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }
}
