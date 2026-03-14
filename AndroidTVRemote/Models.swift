import Foundation

struct QuickLaunchApp: Identifiable {
    let id: String
    let title: String
    let packageName: String
    let accent: String

    static let featured: [QuickLaunchApp] = [
        .init(id: "netflix", title: "Netflix", packageName: "com.netflix.ninja", accent: "#D81F26"),
        .init(id: "youtube", title: "YouTube", packageName: "com.google.android.youtube.tv", accent: "#FF2F2F"),
        .init(id: "prime", title: "Prime Video", packageName: "com.amazon.amazonvideo.livingroom", accent: "#2C84FF"),
        .init(id: "disney", title: "Disney+", packageName: "com.disney.disneyplus", accent: "#1CC7FF")
    ]
}
