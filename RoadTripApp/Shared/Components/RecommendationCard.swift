//
//  RecommendationCard.swift
//  RoadTripApp
//
//  Created by Eric Meyer on 10/2/26.
//

import SwiftUI

struct RecommendationCard: View {
    let recommendation: Recommendation
    var mustHaves: [MustHave] = []   // what the search asked for; each gets a tag saying if the data confirms it

    private var place: Place { recommendation.place }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(place.name, systemImage: place.icon)
                .font(.headline)
                .foregroundStyle(place.color)
            if let reason = recommendation.reason {
                Text(reason).font(.subheadline)
                    .lineLimit(2)   // reasons should be one line; this keeps a long one from growing the card
                    .fixedSize(horizontal: false, vertical: true)   // stacked tags below mustn't squeeze it to one line
            } else if let address = place.address {
                Text(address).font(.subheadline).foregroundStyle(.secondary)
            }
            if recommendation.isCheckingFit {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Checking detour…")
                }
                .font(.caption).foregroundStyle(.secondary)
            } else if let fit = recommendation.routeFit {
                Text("\(fit.detourMinutes) min detour · \(fit.milesAhead, specifier: "%.1f") mi ahead")
                    .font(.caption).foregroundStyle(.secondary)
            }

            tags
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }

    // Rating, Open/Closed, and must-haves in one row, stacked instead when they don't fit (large text).
    @ViewBuilder
    private var tags: some View {
        let tagged = recommendation.mustHavesToTag(mustHaves)
        if recommendation.facts?.rating != nil || recommendation.isOpenNow != nil || !tagged.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { tagList(tagged) }
                VStack(alignment: .leading, spacing: 4) { tagList(tagged) }
            }
        }
    }

    @ViewBuilder
    private func tagList(_ tagged: [MustHave]) -> some View {
        if let rating = recommendation.facts?.rating {
            RatingLabel(rating: rating)
        }
        if let open = recommendation.isOpenNow {
            StatusPill.openNow(open)
        }
        ForEach(tagged, id: \.self) { mustHave in
            StatusPill.mustHave(mustHave, has: recommendation.facts?.has(mustHave))
        }
    }
}

extension Recommendation {
    // The must-haves to tag on a card: once each, in `MustHave` order. Open now is left out
    // when the Open/Closed pill already says it.
    func mustHavesToTag(_ asked: [MustHave]) -> [MustHave] {
        MustHave.allCases.filter { asked.contains($0) && !($0 == .openNow && isOpenNow != nil) }
    }
}

// "★ 9.1/10". Foursquare rates out of 10; the "/10" keeps a 4.5 from passing for a good 5-star score.
private struct RatingLabel: View {
    let rating: Double

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "star.fill").foregroundStyle(.orange)
            HStack(spacing: 0) {
                Text(Formatters.rating(rating)).bold()
                Text("/10").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rated \(Formatters.rating(rating)) out of 10")
    }
}

#Preview("Full facts") {
    RecommendationCard(recommendation: Recommendation.samples[3], mustHaves: [.driveThru])
}

#Preview("No facts") {
    var recommendation = Recommendation.samples[3]
    recommendation.facts = nil
    return VStack {
        RecommendationCard(recommendation: recommendation)                                  // looks like today
        RecommendationCard(recommendation: recommendation, mustHaves: [.driveThru, .openNow])
    }
}

#Preview("Missing rating") {
    RecommendationCard(recommendation: Recommendation.samples[0])   // Shell: open, no rating
}

#Preview("Drive-thru not confirmed") {
    RecommendationCard(recommendation: Recommendation.samples[2], mustHaves: [.driveThru])
}

#Preview("Drive-thru: no") {
    // Ranking removes these; this is the safety net.
    RecommendationCard(recommendation: Recommendation.samples[1], mustHaves: [.driveThru])
}

#Preview("Long reason") {
    var recommendation = Recommendation.samples[3]
    recommendation.reason = "Fast food you like with a drive-thru that moves fast, and only four minutes out of your way before a long stretch of I-40 with nothing else open"
    return RecommendationCard(recommendation: recommendation, mustHaves: [.driveThru, .openNow])
}

#Preview("Large text") {
    RecommendationCard(recommendation: Recommendation.samples[2], mustHaves: [.driveThru])
        .environment(\.dynamicTypeSize, .accessibility2)
}
