import AppKit
import QuadCore
import SwiftUI
import WebKit

/// Модальное окно авторизации Яндекс Музыки и SoundCloud на WKWebView.
struct ProviderAuthSheet: View {
    let provider: MusicProviderID
    let onYandexToken: (String) -> Void
    let onSoundCloudCredentials: (SoundCloudCredentials) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var showManualToken = false
    @State private var manualToken = ""
    @State private var manualClientId = ""
    @State private var statusMessage = ""

    var body: some View {
        VStack(spacing: 0) {
            // Заголовок Liquid Glass
            HStack(spacing: 12) {
                Image(systemName: provider == .yandex ? "music.note" : "cloud.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(provider == .yandex ? Color.yellow : Color.orange)
                    .frame(width: 34, height: 34)
                    .glassEffect(.regular, in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Вход в \(provider.displayName)")
                        .font(.headline)
                    Text(statusMessage.isEmpty ? subtitleText : statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                QuadGlassPillButton(height: 28, horizontalPadding: 12) {
                    withAnimation(.snappy) {
                        showManualToken.toggle()
                    }
                } label: {
                    Text(showManualToken ? "Через браузер" : "Ввести токен")
                }

                QuadGlassCircleButton(size: 28) {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            if showManualToken {
                manualTokenView
            } else {
                AuthWebView(
                    provider: provider,
                    onYandexToken: { token in
                        statusMessage = "Токен получен!"
                        onYandexToken(token)
                        dismiss()
                    },
                    onSoundCloudCredentials: { creds in
                        statusMessage = "Сессия SoundCloud получена!"
                        onSoundCloudCredentials(creds)
                        dismiss()
                    }
                )
            }
        }
        .frame(width: 480, height: 680)
        .background(.ultraThinMaterial)
    }

    private var subtitleText: String {
        switch provider {
        case .yandex: "Войдите в Яндекс ID — токен подхватится автоматически"
        case .soundcloud: "Войдите в аккаунт SoundCloud — сессия перехватится автоматически"
        default: ""
        }
    }

    private var manualTokenView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(provider == .yandex
                 ? "Вставьте OAuth-токен Яндекс Музыки:"
                 : "Вставьте OAuth-токен и client_id SoundCloud:")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            SecureField("OAuth токен", text: $manualToken)
                .textFieldStyle(.roundedBorder)

            if provider == .soundcloud {
                TextField("client_id", text: $manualClientId)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                QuadPrimaryPillButton(
                    accent: .white,
                    height: 36,
                    horizontalPadding: 18,
                    disabled: manualToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || (provider == .soundcloud && manualClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                ) {
                    let trimmed = manualToken.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    if provider == .yandex {
                        onYandexToken(trimmed)
                        dismiss()
                    } else if provider == .soundcloud {
                        let cid = manualClientId.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cid.isEmpty else { return }
                        onSoundCloudCredentials(SoundCloudCredentials(token: trimmed, clientId: cid))
                        dismiss()
                    }
                } label: {
                    Text("Подключить")
                }
            }

            Spacer()
        }
        .padding(24)
    }
}

private struct AuthWebView: NSViewRepresentable {
    let provider: MusicProviderID
    let onYandexToken: (String) -> Void
    let onSoundCloudCredentials: (SoundCloudCredentials) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(provider: provider, onYandexToken: onYandexToken, onSoundCloudCredentials: onSoundCloudCredentials)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()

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
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

        let targetURL = provider == .yandex ? YandexMusicProvider.authURL : SoundCloudProvider.loginURL
        webView.load(URLRequest(url: targetURL))
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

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
