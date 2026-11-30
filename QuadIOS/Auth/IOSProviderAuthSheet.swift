import QuadCore
import SwiftUI
import UIKit
import WebKit

/// Экран авторизации Яндекс Музыки и SoundCloud для iOS на WKWebView + ручной ввод токена.
struct IOSProviderAuthSheet: View {
    let provider: MusicProviderID
    let onYandexToken: (String) -> Void
    let onSoundCloudCredentials: (SoundCloudCredentials) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var showManual = false
    @State private var manualToken = ""
    @State private var manualClientId = ""

    var body: some View {
        NavigationStack {
            Group {
                if showManual {
                    Form {
                        Section {
                            SecureField("OAuth токен", text: $manualToken)
                            if provider == .soundcloud {
                                TextField("client_id", text: $manualClientId)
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
                                    guard !cid.isEmpty else { return }
                                    onSoundCloudCredentials(SoundCloudCredentials(token: trimmed, clientId: cid))
                                    dismiss()
                                }
                            }
                            .disabled(manualToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                      || (provider == .soundcloud && manualClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Color.black)
                } else {
                    IOSAuthWebView(
                        provider: provider,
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

private struct IOSAuthWebView: UIViewRepresentable {
    let provider: MusicProviderID
    let onYandexToken: (String) -> Void
    let onSoundCloudCredentials: (SoundCloudCredentials) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(provider: provider, onYandexToken: onYandexToken, onSoundCloudCredentials: onSoundCloudCredentials)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true

        if provider == .soundcloud {
            let scriptSource = """
            (function() {
              if (window.__quadHooked) return;
              window.__quadHooked = true;
              function report(url, auth) {
                try {
                  if (!url || !auth) return;
                  var u = new URL(url, location.href);
                  if (u.hostname !== 'api-v2.soundcloud.com') return;
                  var clientId = u.searchParams.get('client_id');
                  var m = /^OAuth\\s+(.+)$/i.exec(auth);
                  if (clientId && m && m[1]) {
                    window.webkit.messageHandlers.quadAuth.postMessage({ token: m[1], clientId: clientId });
                  }
                } catch (e) {}
              }
              var origFetch = window.fetch;
              window.fetch = function(input, init) {
                try {
                  var url = (typeof input === 'string') ? input : (input && input.url);
                  var headers = (init && init.headers) || (input && input.headers);
                  var auth = null;
                  if (headers && typeof headers.get === 'function') auth = headers.get('Authorization') || headers.get('authorization');
                  else if (headers && typeof headers === 'object') {
                    for (var k in headers) { if (k.toLowerCase() === 'authorization') auth = headers[k]; }
                  }
                  if (url && auth) report(url, auth);
                } catch (e) {}
                return origFetch.apply(this, arguments);
              };
              var origOpen = XMLHttpRequest.prototype.open;
              var origSetHeader = XMLHttpRequest.prototype.setRequestHeader;
              XMLHttpRequest.prototype.open = function(method, url) {
                this.__quadUrl = url;
                return origOpen.apply(this, arguments);
              };
              XMLHttpRequest.prototype.setRequestHeader = function(name, value) {
                if (name && name.toLowerCase() === 'authorization' && this.__quadUrl) {
                  report(this.__quadUrl, value);
                }
                return origSetHeader.apply(this, arguments);
              };
            })();
            """
            let script = WKUserScript(source: scriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: false)
            config.userContentController.addUserScript(script)
            config.userContentController.add(context.coordinator, name: "quadAuth")
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

        let targetURL = provider == .yandex ? YandexMusicProvider.authURL : SoundCloudProvider.loginURL
        webView.load(URLRequest(url: targetURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let provider: MusicProviderID
        let onYandexToken: (String) -> Void
        let onSoundCloudCredentials: (SoundCloudCredentials) -> Void
        private var finished = false

        init(
            provider: MusicProviderID,
            onYandexToken: @escaping (String) -> Void,
            onSoundCloudCredentials: @escaping (SoundCloudCredentials) -> Void
        ) {
            self.provider = provider
            self.onYandexToken = onYandexToken
            self.onSoundCloudCredentials = onSoundCloudCredentials
        }

        private func inspectYandex(url: URL?) -> Bool {
            guard provider == .yandex, !finished, let url,
                  let token = YandexMusicProvider.extractToken(from: url) else {
                return false
            }
            finished = true
            DispatchQueue.main.async { [onYandexToken] in
                onYandexToken(token)
            }
            return true
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            if inspectYandex(url: navigationAction.request.url) {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
            _ = inspectYandex(url: webView.url)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            _ = inspectYandex(url: webView.url)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard provider == .soundcloud, !finished,
                  let body = message.body as? [String: Any],
                  let token = body["token"] as? String,
                  let clientId = body["clientId"] as? String else { return }
            finished = true

            message.webView?.configuration.websiteDataStore.httpCookieStore.getAllCookies { [onSoundCloudCredentials] cookies in
                let scCookies = cookies
                    .filter { $0.domain.contains("soundcloud.com") }
                    .map { "\($0.name)=\($0.value)" }
                    .joined(separator: "; ")
                let creds = SoundCloudCredentials(
                    token: token,
                    clientId: clientId,
                    cookieHeader: scCookies.isEmpty ? nil : scCookies
                )
                DispatchQueue.main.async {
                    onSoundCloudCredentials(creds)
                }
            }
        }
    }
}
