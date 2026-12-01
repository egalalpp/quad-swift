import QuadCore
import SwiftUI
import UIKit
import WebKit

/// Экран авторизации Яндекс Музыки и SoundCloud для iOS:
/// - WKWebView с поддержкой popups (Google/Apple OAuth внутри SoundCloud)
/// - 4-уровневый перехват SoundCloud: JS fetch/XHR + Performance API + опрос WKHTTPCookieStore (`oauth_token`) + авто-извлечение `client_id` из JS-бандла + проверка `/me`
/// - Ручной ввод токена как запасной вариант.
struct IOSProviderAuthSheet: View {
    let provider: MusicProviderID
    let onYandexToken: (String) -> Void
    let onSoundCloudCredentials: (SoundCloudCredentials) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var showManual = false
    @State private var manualToken = ""
    @State private var manualClientId = ""
    @State private var statusBanner: String? = nil
    @State private var manualCheckTrigger = 0

    var body: some View {
        NavigationStack {
            Group {
                if showManual {
                    Form {
                        Section {
                            SecureField("OAuth токен", text: $manualToken)
                            if provider == .soundcloud {
                                TextField("client_id (необязательно — найдём сами)", text: $manualClientId)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                            }
                        } header: {
                            Text(provider == .yandex ? "OAuth-токен Яндекс Музыки" : "Сессия SoundCloud")
                        } footer: {
                            Text("Токен сохраняется локально в защищённом iOS Keychain.")
                        }

                        Section {
                            Button("Подключить") {
                                let trimmed = manualToken.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !trimmed.isEmpty else { return }
                                if provider == .yandex {
                                    onYandexToken(trimmed)
                                    dismiss()
                                } else {
                                    let cid = manualClientId.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if !cid.isEmpty {
                                        onSoundCloudCredentials(SoundCloudCredentials(token: trimmed, clientId: cid))
                                        dismiss()
                                    } else {
                                        statusBanner = "Подбираем client_id SoundCloud..."
                                        Task {
                                            if let resolved = await SoundCloudClientIDResolver.fetchWorkingClientID(token: trimmed) {
                                                onSoundCloudCredentials(SoundCloudCredentials(token: trimmed, clientId: resolved))
                                                dismiss()
                                            } else {
                                                statusBanner = "Не удалось проверить токен — проверь токен или укажи client_id"
                                            }
                                        }
                                    }
                                }
                            }
                            .disabled(manualToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Color.black)
                } else {
                    VStack(spacing: 0) {
                        if provider == .soundcloud {
                            HStack(spacing: 10) {
                                if let banner = statusBanner {
                                    ProgressView().controlSize(.small).tint(.white)
                                    Text(banner)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                } else {
                                    Text("Войди в аккаунт — сессия подключится сама")
                                        .font(.system(size: 12))
                                        .foregroundStyle(QuadPalette.muted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button("Готово") {
                                    manualCheckTrigger += 1
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.14), in: Capsule())
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color(white: 0.08))
                        }

                        IOSAuthWebView(
                            provider: provider,
                            manualCheckTrigger: manualCheckTrigger,
                            onStatusChange: { msg in
                                statusBanner = msg
                            },
                            onYandexToken: { token in
                                onYandexToken(token)
                                dismiss()
                            },
                            onSoundCloudCredentials: { creds in
                                onSoundCloudCredentials(creds)
                                dismiss()
                            }
                        )
                        .ignoresSafeArea(edges: .bottom)
                    }
                }
            }
            .navigationTitle("Вход в \(provider.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(showManual ? "Браузер" : "Токен") {
                        withAnimation(.snappy) { showManual.toggle() }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Автоматическое извлечение актуального `client_id` SoundCloud из официальных JS-бандлов + проверка токена через `/me`.
enum SoundCloudClientIDResolver {
    private static let desktopUA =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    static func verify(token: String, clientId: String, cookies: String? = nil) async -> Bool {
        var comps = URLComponents(string: "https://api-v2.soundcloud.com/me")
        comps?.queryItems = [URLQueryItem(name: "client_id", value: clientId)]
        guard let url = comps?.url else { return false }

        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(desktopUA, forHTTPHeaderField: "User-Agent")
        if let cookies, !cookies.isEmpty {
            req.setValue(cookies, forHTTPHeaderField: "Cookie")
        }
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            return (200..<300).contains(code)
        } catch {
            return false
        }
    }

    static func fetchWorkingClientID(token: String, cookies: String? = nil) async -> String? {
        var req = URLRequest(url: URL(string: "https://soundcloud.com/")!, timeoutInterval: 15)
        req.setValue(desktopUA, forHTTPHeaderField: "User-Agent")
        guard let (htmlData, _) = try? await URLSession.shared.data(for: req),
              let html = String(data: htmlData, encoding: .utf8) else {
            return nil
        }

        let scriptPattern = #"https://a-v2\.sndcdn\.com/assets/[^"'\s]+\.js"#
        guard let scriptRegex = try? NSRegularExpression(pattern: scriptPattern) else { return nil }
        let fullRange = NSRange(html.startIndex..., in: html)
        let matches = scriptRegex.matches(in: html, range: fullRange)
        let scriptURLs: [URL] = matches.compactMap { match in
            guard let range = Range(match.range, in: html) else { return nil }
            return URL(string: String(html[range]))
        }

        let clientPattern = #"client_id\s*[:=]\s*["']([a-zA-Z0-9]{24,40})["']"#
        guard let clientRegex = try? NSRegularExpression(pattern: clientPattern) else { return nil }

        // Последние бандлы SoundCloud содержат client_id приложения
        var tried: Set<String> = []
        for url in scriptURLs.reversed().prefix(8) {
            var jsReq = URLRequest(url: url, timeoutInterval: 15)
            jsReq.setValue(desktopUA, forHTTPHeaderField: "User-Agent")
            guard let (jsData, _) = try? await URLSession.shared.data(for: jsReq),
                  let js = String(data: jsData, encoding: .utf8) else { continue }

            let jsRange = NSRange(js.startIndex..., in: js)
            for m in clientRegex.matches(in: js, range: jsRange) {
                guard m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: js) else { continue }
                let candidate = String(js[r])
                guard tried.insert(candidate).inserted else { continue }
                if await verify(token: token, clientId: candidate, cookies: cookies) {
                    return candidate
                }
            }
        }
        return nil
    }
}

private struct IOSAuthWebView: UIViewRepresentable {
    let provider: MusicProviderID
    let manualCheckTrigger: Int
    let onStatusChange: (String?) -> Void
    let onYandexToken: (String) -> Void
    let onSoundCloudCredentials: (SoundCloudCredentials) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            provider: provider,
            onStatusChange: onStatusChange,
            onYandexToken: onYandexToken,
            onSoundCloudCredentials: onSoundCloudCredentials
        )
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        if provider == .soundcloud {
            // Захватываем client_id и OAuth-токен из ЛЮБЫХ запросов (api-v2, api-mobi, soundcloud.com) + Performance entries
            let scriptSource = """
            (function() {
              if (window.__quadHooked) return;
              window.__quadHooked = true;

              function emit(data) {
                try { window.webkit.messageHandlers.quadAuth.postMessage(data); } catch (e) {}
              }

              function inspectUrl(rawUrl, authHeader) {
                try {
                  if (!rawUrl) return;
                  var u = new URL(rawUrl, location.href);
                  var host = (u.hostname || '').toLowerCase();
                  if (host.indexOf('soundcloud.com') === -1) return;
                  var cid = u.searchParams.get('client_id');
                  var tok = u.searchParams.get('oauth_token');
                  if (!tok && authHeader) {
                    var m = /^(?:OAuth|Bearer)\\s+(.+)$/i.exec(authHeader.trim());
                    if (m && m[1]) tok = m[1];
                  }
                  if (cid || tok) {
                    emit({ clientId: cid || '', token: tok || '' });
                  }
                } catch (e) {}
              }

              var origFetch = window.fetch;
              window.fetch = function(input, init) {
                try {
                  var url = (typeof input === 'string') ? input : (input && input.url);
                  var headers = (init && init.headers) || (input && input.headers);
                  var auth = null;
                  if (headers && typeof headers.get === 'function') {
                    auth = headers.get('Authorization') || headers.get('authorization');
                  } else if (headers && typeof headers === 'object') {
                    for (var k in headers) {
                      if (k.toLowerCase() === 'authorization') { auth = headers[k]; break; }
                    }
                  }
                  inspectUrl(url, auth);
                } catch (e) {}
                return origFetch.apply(this, arguments);
              };

              var origOpen = XMLHttpRequest.prototype.open;
              var origSetHeader = XMLHttpRequest.prototype.setRequestHeader;
              XMLHttpRequest.prototype.open = function(method, url) {
                this.__quadUrl = url;
                inspectUrl(url, null);
                return origOpen.apply(this, arguments);
              };
              XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
                if (name && name.toLowerCase() === 'authorization' && this.__quadUrl) {
                  inspectUrl(this.__quadUrl, value);
                }
                return origSetHeader.apply(this, arguments);
              };

              setInterval(function() {
                try {
                  var entries = performance.getEntriesByType('resource') || [];
                  for (var i = Math.max(0, entries.length - 40); i < entries.length; i++) {
                    var name = entries[i] && entries[i].name;
                    if (name && name.indexOf('client_id=') !== -1) {
                      inspectUrl(name, null);
                    }
                  }
                } catch (e) {}
              }, 1200);
            })();
            """
            let script = WKUserScript(source: scriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: false)
            config.userContentController.addUserScript(script)
            config.userContentController.add(context.coordinator, name: "quadAuth")
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black

        // Для SoundCloud используем Safari UA без принудительного редиректа в App Store
        if provider == .yandex {
            webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        }

        context.coordinator.attach(webView: webView)

        let targetURL = provider == .yandex ? YandexMusicProvider.authURL : SoundCloudProvider.loginURL
        webView.load(URLRequest(url: targetURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if context.coordinator.lastManualCheck != manualCheckTrigger {
            context.coordinator.lastManualCheck = manualCheckTrigger
            context.coordinator.triggerManualCheck()
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        coordinator.stopPolling()
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "quadAuth")
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        let provider: MusicProviderID
        let onStatusChange: (String?) -> Void
        let onYandexToken: (String) -> Void
        let onSoundCloudCredentials: (SoundCloudCredentials) -> Void

        var lastManualCheck: Int = 0
        private weak var webView: WKWebView?
        private var finished = false
        private var isVerifying = false
        private var capturedClientId: String?
        private var capturedToken: String?
        private var failedTokens: Set<String> = []
        private var pollTask: Task<Void, Never>?

        init(
            provider: MusicProviderID,
            onStatusChange: @escaping (String?) -> Void,
            onYandexToken: @escaping (String) -> Void,
            onSoundCloudCredentials: @escaping (SoundCloudCredentials) -> Void
        ) {
            self.provider = provider
            self.onStatusChange = onStatusChange
            self.onYandexToken = onYandexToken
            self.onSoundCloudCredentials = onSoundCloudCredentials
        }

        func attach(webView: WKWebView) {
            self.webView = webView
            if provider == .soundcloud {
                startCookiePolling()
            }
        }

        func stopPolling() {
            pollTask?.cancel()
            pollTask = nil
        }

        func triggerManualCheck() {
            guard provider == .soundcloud, !finished else { return }
            failedTokens.removeAll()
            onStatusChange("Проверяем сессию SoundCloud...")
            Task { [weak self] in
                await self?.checkSoundCloudCookiesAndConnect(forceStatusOnMiss: true)
            }
        }

        private func startCookiePolling() {
            pollTask?.cancel()
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    guard let self, !self.finished else { return }
                    await self.checkSoundCloudCookiesAndConnect(forceStatusOnMiss: false)
                }
            }
        }

        private func inspectYandex(url: URL?) -> Bool {
            guard provider == .yandex, !finished, let url,
                  let token = YandexMusicProvider.extractToken(from: url) else {
                return false
            }
            finished = true
            onYandexToken(token)
            return true
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            if let url = navigationAction.request.url {
                if inspectYandex(url: url) {
                    decisionHandler(.cancel)
                    return
                }
                // Блокируем попытки SoundCloud перекинуть в App Store / нативное приложение soundcloud://
                if provider == .soundcloud {
                    let scheme = (url.scheme ?? "").lowercased()
                    if scheme == "soundcloud" || scheme == "itms-apps" || scheme == "itms-appss" {
                        decisionHandler(.cancel)
                        return
                    }
                    if let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
                       let cid = comps.queryItems?.first(where: { $0.name == "client_id" })?.value,
                       !cid.isEmpty {
                        capturedClientId = cid
                    }
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
            _ = inspectYandex(url: webView.url)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            _ = inspectYandex(url: webView.url)
            if provider == .soundcloud && !finished {
                Task { [weak self] in
                    await self?.checkSoundCloudCookiesAndConnect(forceStatusOnMiss: false)
                }
            }
        }

        // Поддержка popup-окон (вход через Google / Apple / Facebook в SoundCloud)
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil || !(navigationAction.targetFrame?.isMainFrame ?? true) {
                webView.load(navigationAction.request)
            }
            return nil
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard provider == .soundcloud, !finished,
                  let body = message.body as? [String: Any] else { return }

            if let cid = body["clientId"] as? String, !cid.isEmpty {
                capturedClientId = cid
            }
            if let tok = body["token"] as? String, !tok.isEmpty {
                capturedToken = tok
            }

            if capturedToken != nil {
                Task { [weak self] in
                    await self?.checkSoundCloudCookiesAndConnect(forceStatusOnMiss: false)
                }
            }
        }

        private func checkSoundCloudCookiesAndConnect(forceStatusOnMiss: Bool) async {
            guard !finished, !isVerifying, let webView else { return }

            let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
            let scCookies = cookies.filter { $0.domain.lowercased().contains("soundcloud.com") }

            let cookieHeader = scCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            let cookieTokenRaw = scCookies.first(where: { $0.name == "oauth_token" })?.value
            let cookieToken = cookieTokenRaw?
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                .removingPercentEncoding

            let candidateToken = (capturedToken?.isEmpty == false ? capturedToken : nil)
                ?? (cookieToken?.isEmpty == false ? cookieToken : nil)

            guard let token = candidateToken, !token.isEmpty else {
                if forceStatusOnMiss {
                    onStatusChange("Сначала заверши вход в SoundCloud")
                }
                return
            }

            if failedTokens.contains(token) && !forceStatusOnMiss {
                return
            }

            isVerifying = true
            defer { isVerifying = false }

            onStatusChange("Подключаем SoundCloud...")

            // 1. Если уже перехватили client_id из JS — проверяем его напрямую
            if let cid = capturedClientId, !cid.isEmpty {
                let ok = await SoundCloudClientIDResolver.verify(
                    token: token,
                    clientId: cid,
                    cookies: cookieHeader.isEmpty ? nil : cookieHeader
                )
                if ok {
                    completeSoundCloud(token: token, clientId: cid, cookieHeader: cookieHeader)
                    return
                }
            }

            // 2. Иначе автоматически вытаскиваем свежий client_id из бандлов SoundCloud
            if let resolvedCid = await SoundCloudClientIDResolver.fetchWorkingClientID(
                token: token,
                cookies: cookieHeader.isEmpty ? nil : cookieHeader
            ) {
                completeSoundCloud(token: token, clientId: resolvedCid, cookieHeader: cookieHeader)
                return
            }

            failedTokens.insert(token)
            onStatusChange(forceStatusOnMiss ? "Сессия ещё не активна — войди в аккаунт" : nil)
        }

        private func completeSoundCloud(token: String, clientId: String, cookieHeader: String) {
            guard !finished else { return }
            finished = true
            stopPolling()
            onStatusChange(nil)
            let creds = SoundCloudCredentials(
                token: token,
                clientId: clientId,
                cookieHeader: cookieHeader.isEmpty ? nil : cookieHeader
            )
            onSoundCloudCredentials(creds)
        }
    }
}
