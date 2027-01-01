import Foundation

/// Web pages the apps open.
enum AppLinks {
    /// What Twofold keeps and who can see it. Apple asks for this link inside the app, and the same
    /// address goes in App Store Connect.
    static let privacy = URL(string: "https://www.contnue.com/twofold/privacy")!
}
