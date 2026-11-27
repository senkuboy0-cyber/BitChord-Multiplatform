import SwiftUI
import AuthenticationServices

/// Google sign-in for YouTube Music, the way the Android app does it: the
/// real accounts.google.com web login (2FA, passkeys, everything works),
/// completing into music.youtube.com. On Android that is a WebView whose
/// cookies are read out; on iOS the shared cookie store holds them instead,
/// so the session lands in HTTPCookieStorage.shared and every Ktor request
/// after that carries it.
///
/// This is the only account flow the iOS app has: no Spotify, no Discord,
/// no Last.fm — just the Google account, exactly as asked.
@MainActor
final class GoogleSignIn: NSObject, ObservableObject {

    static let shared = GoogleSignIn()

    /// The account's channel name once signed in, or nil.
    @Published private(set) var accountName: String?

    private var session: ASWebAuthenticationSession?

    override private init() {
        super.init()
        accountName = UserDefaults.standard.string(forKey: "googleAccountName")
    }

    /// Whether a YouTube Music cookie is sitting in the shared store.
    var isSignedIn: Bool {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        return cookies.contains { $0.domain.contains("youtube.com") && $0.name == "SID" }
    }

    /// Presents the system web-authentication sheet and signs in. The sheet
    /// runs the same LOGIN_URL the Android WebView does; when Google lands
    /// on music.youtube.com the session cookies have already been written by
    /// the shared store, and the display name is read from the page.
    func signIn(presentationContext: ASPresentationAnchor) async -> Bool {
        // Sign-in state is read from cookies that already exist; a fresh
        // session clears Google's cookies so an existing login is not
        // silently reused across accounts (the Android flow does the same).
        clearGoogleCookies(exceptYouTubeMusic: true)

        let loginURL = URL(string:
            "https://accounts.google.com/ServiceLogin" +
            "?ltmpl=music&service=youtube&prompt=select_account" +
            "&continue=https%3A%2F%2Fmusic.youtube.com%2F"
        )!

        return await withCheckedContinuation { cont in
            // ASWebAuthenticationSession needs a scheme to call back on.
            // Google never redirects to it — the sign-in completes inside
            // the sheet — but the session needs somewhere to "end", so the
            // login completes when the user dismisses having signed in, and
            // the cookies already written decide the outcome.
            let session = ASWebAuthenticationSession(
                url: loginURL,
                callbackURLScheme: "bitchord"
            ) { callbackURL, error in
                Task { @MainActor in
                    if error != nil {
                        // Cancelled, or the sheet closed without the redirect.
                        // The cookies themselves answer whether a session
                        // landed anyway — the same check the Android flow's
                        // capture step makes.
                        let signedIn = Self.cookiesHoldSession()
                        if signedIn {
                            let name = await Self.readAccountName()
                            self.accountName = name
                            UserDefaults.standard.set(name, forKey: "googleAccountName")
                        }
                        cont.resume(returning: signedIn)
                        return
                    }
                    _ = callbackURL
                    // The shared cookie store now holds the session. Read the
                    // name off the signed-in page.
                    let name = await Self.readAccountName()
                    self.accountName = name
                    UserDefaults.standard.set(name, forKey: "googleAccountName")
                    cont.resume(returning: name != nil || Self.cookiesHoldSession())
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            session.start()
            self.session = session
        }
    }

    func signOut() {
        clearGoogleCookies(exceptYouTubeMusic: false)
        accountName = nil
        UserDefaults.standard.removeObject(forKey: "googleAccountName")
    }

    // MARK: - Cookie jar

    private func clearGoogleCookies(exceptYouTubeMusic: Bool) {
        let storage = HTTPCookieStorage.shared
        for cookie in storage.cookies ?? [] {
            let isGoogle = cookie.domain.contains("google.com") ||
                cookie.domain.contains("youtube.com") ||
                cookie.domain.contains("accounts.google.com")
            guard isGoogle else { continue }
            // A channel switch keeps the YouTube cookies; a full sign-in
            // clears the account cookies Google itself set but leaves the
            // music session the app is about to replace anyway.
            if exceptYouTubeMusic && cookie.domain.hasSuffix("music.youtube.com") { continue }
            storage.deleteCookie(cookie)
        }
    }

    private static func cookiesHoldSession() -> Bool {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        return cookies.contains { $0.domain.hasSuffix("youtube.com") && $0.name == "SID" }
    }

    // MARK: - Reading the account

    /// Reads the signed-in listener's name off music.youtube.com's own page
    /// — the same "confirm the profile shown by the live page" the Android
    /// login screen does after the redirect.
    private static func readAccountName() async -> String? {
        guard let url = URL(string: "https://music.youtube.com") else { return nil }
        var request = URLRequest(url: url)
        guard let header = cookieHeader else { return nil }
        request.setValue(header, forHTTPHeaderField: "Cookie")
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        guard let html = String(data: data, encoding: .utf8) else { return nil }
        // ytcfg's "ACCOUNT_NAME" is the page's own statement of who is
        // signed in.
        if let range = html.range(of: "\"ACCOUNT_NAME\":\"") {
            let rest = html[range.upperBound...]
            if let end = rest.firstIndex(of: "\"") {
                return String(rest[..<end]).replacingOccurrences(of: "\\u0026", with: "&")
            }
        }
        return nil
    }

    private static var cookieHeader: String? {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        let relevant = cookies.filter { $0.domain.contains("youtube.com") }
        guard !relevant.isEmpty else { return nil }
        return relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }
}

extension GoogleSignIn: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        // The key window the sheet hangs from.
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first ?? ASPresentationAnchor()
    }
}
