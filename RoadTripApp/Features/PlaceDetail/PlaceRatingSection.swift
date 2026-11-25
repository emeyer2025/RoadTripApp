//
//  PlaceRatingSection.swift
//  RoadTripApp
//

import SwiftUI

// Like and Dislike on Place Detail: the one place in the app that adds a visit.
// Either button marks the place visited; tapping the chosen one again clears it but keeps the visit,
// like the Visited list's swipe. Ranking reads these, so Like moves a place up and Dislike moves it to the bottom.
// Styled like the trip buttons above: a chosen button fills and says so in the past tense ("In Your Trip").
struct PlaceRatingSection: View {
    let place: Place

    @Environment(FeedbackStore.self) private var feedback

    var body: some View {
        let visit = feedback.feedback(for: place.id)
        Section {
            if let message = feedback.errorMessage {
                RetryRow(message: message) {
                    Task { await feedback.load() }
                }
            }

            HStack {
                rateButton(liked: true, visit: visit)
                rateButton(liked: false, visit: visit)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } header: {
            // Changes show right away, so only the first load from Supabase needs a sign.
            if feedback.isLoading {
                ProgressView().controlSize(.mini)
            }
        } footer: {
            // Says what the tap did, since a dislike sends the place to the bottom of results.
            if let visit {
                HStack(alignment: .firstTextBaseline) {
                    Text(Self.status(for: visit))
                    Spacer()
                    Button("Remove") {
                        feedback.remove(place.id)
                    }
                    .buttonStyle(.borderless)
                    .font(.footnote)   // a footer's button is body-size otherwise
                    .accessibilityLabel("Remove Visit")
                }
            }
        }
    }

    static func buttonTitle(liked: Bool, isOn: Bool) -> String {
        switch (liked, isOn) {
        case (true, false): "Like"
        case (true, true): "Liked"
        case (false, false): "Dislike"
        case (false, true): "Disliked"
        }
    }

    // "Visited Nov 24 · Moves up in chips and asks". The year shows only for an older visit.
    static func status(for visit: PlaceFeedback, now: Date = .now) -> String {
        let thisYear = Calendar.current.isDate(visit.visitedAt, equalTo: now, toGranularity: .year)
        let day = thisYear
            ? visit.visitedAt.formatted(.dateTime.month(.abbreviated).day())
            : visit.visitedAt.formatted(.dateTime.month(.abbreviated).day().year())
        switch visit.liked {
        case true?: return "Visited \(day) · Moves up in chips and asks"
        case false?: return "Visited \(day) · Moves down in chips and asks"
        case nil: return "Visited \(day)"
        }
    }

    @ViewBuilder
    private func rateButton(liked: Bool, visit: PlaceFeedback?) -> some View {
        let isOn = visit?.liked == liked
        let button = Button {
            feedback.toggleLiked(liked, for: place)
        } label: {
            Label(Self.buttonTitle(liked: liked, isOn: isOn),
                  systemImage: (liked ? "hand.thumbsup" : "hand.thumbsdown") + (isOn ? ".fill" : ""))
                .frame(maxWidth: .infinity)
                .foregroundStyle(isOn ? Color.white : Color.accentColor)   // a list tints icons blue, which vanishes on the blue button
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
        if isOn {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }
}

#if DEBUG
private let previewPlace = Recommendation.samples[0].place

private func previewVisit(liked: Bool?) -> [PlaceFeedback] {
    [PlaceFeedback(place: previewPlace, liked: liked, visitedAt: .now.addingTimeInterval(-3 * 86_400))]
}

#Preview("Not visited") {
    @Previewable @State var feedback = FeedbackStore.preview(PreviewFeedbackBackend())
    List { PlaceRatingSection(place: previewPlace) }
        .environment(feedback)
        .task { await feedback.load() }
}

#Preview("Visited, no rating") {
    @Previewable @State var feedback = FeedbackStore.preview(PreviewFeedbackBackend(rows: previewVisit(liked: nil)))
    List { PlaceRatingSection(place: previewPlace) }
        .environment(feedback)
        .task { await feedback.load() }
}

#Preview("Liked") {
    @Previewable @State var feedback = FeedbackStore.preview(PreviewFeedbackBackend(rows: previewVisit(liked: true)))
    List { PlaceRatingSection(place: previewPlace) }
        .environment(feedback)
        .task { await feedback.load() }
}

#Preview("Disliked") {
    @Previewable @State var feedback = FeedbackStore.preview(PreviewFeedbackBackend(rows: previewVisit(liked: false)))
    List { PlaceRatingSection(place: previewPlace) }
        .environment(feedback)
        .task { await feedback.load() }
}

#Preview("Loading") {
    @Previewable @State var feedback = FeedbackStore.preview(PreviewFeedbackBackend(hangs: true))
    List { PlaceRatingSection(place: previewPlace) }
        .environment(feedback)
        .task { await feedback.load() }
}

#Preview("Error") {
    @Previewable @State var feedback = FeedbackStore.preview(PreviewFeedbackBackend(fails: true))
    List { PlaceRatingSection(place: previewPlace) }
        .environment(feedback)
        .task { await feedback.load() }
}
#endif
