// From Hex (https://github.com/anomalyco/hex), ios/HEXKeyboard/KeyboardWebCapture.swift, commit
// 0b1583898fa540ce56d1028b6f500183b397801b. MIT License, Copyright (c) 2026 Christopher Langton. See NOTICE.
// Changed: it only records. Its timing, the choice of a microphone and opening a lost microphone again are left out,
// and the page says when the microphone is lost.
import UIKit
import WebKit

/// Records inside the keyboard. iOS gives a keyboard no microphone, but a web page in it can have one with
/// `getUserMedia`, under the app's microphone permission. The page is in the build and loads nothing.
///
/// The keyboard's Info.plist needs `NSMicrophoneUsageDescription`: without it `navigator.mediaDevices` is undefined.
@MainActor
final class KeyboardWebCapture: NSObject, TakeCapture, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
  var onEvent: ((TakeEvent) -> Void)?
  private let webView: WKWebView
  private var isLoaded = false
  private var startWhenLoaded = false

  init(host: UIView) {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.allowsInlineMediaPlayback = true
    configuration.mediaTypesRequiringUserActionForPlayback = []
    webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 2, height: 2), configuration: configuration)
    super.init()
    webView.configuration.userContentController.add(WeakMessageHandler(self), name: "hex")
    webView.navigationDelegate = self
    webView.uiDelegate = self
    webView.isUserInteractionEnabled = false
    webView.accessibilityElementsHidden = true
    // Not hidden: WebKit pauses a page that is not on screen.
    webView.alpha = 0.02
    host.addSubview(webView)
    // Only a secure page gets a microphone, so it has an https address, of a host that cannot exist.
    webView.loadHTMLString(Self.page, baseURL: URL(string: "https://keyboard.invalid/"))
  }

  func start() {
    guard isLoaded else {
      startWhenLoaded = true
      return
    }
    webView.evaluateJavaScript("hexStart()")
  }

  func stop() {
    startWhenLoaded = false
    webView.evaluateJavaScript("hexStop(false)")
  }

  /// Takes the page away, and the microphone with it.
  func close() {
    onEvent = nil
    startWhenLoaded = false
    webView.evaluateJavaScript("hexStop(true)")
    webView.loadHTMLString("", baseURL: nil)
    webView.stopLoading()
    webView.navigationDelegate = nil
    webView.uiDelegate = nil
    webView.configuration.userContentController.removeScriptMessageHandler(forName: "hex")
    webView.removeFromSuperview()
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    isLoaded = true
    if startWhenLoaded {
      startWhenLoaded = false
      start()
    }
  }

  func webView(
    _ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
    initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
    decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
  ) {
    decisionHandler(type == .microphone ? .grant : .deny)
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    isLoaded = false
    onEvent?(.lost("the page ended"))
  }

  func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
    guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
    switch type {
    case "started": onEvent?(.started(sampleRate: (body["rate"] as? Double) ?? 0))
    case "pcm":
      guard let encoded = body["data"] as? String, let data = Data(base64Encoded: encoded) else { return }
      onEvent?(.samples(data))
    case "lost": onEvent?(.lost((body["cause"] as? String) ?? "unknown"))
    case "stopped": onEvent?(.stopped)
    case "error": onEvent?(.failed((body["message"] as? String) ?? "unknown"))
    default: break
    }
  }

  private static let page = """
    <!doctype html><meta charset="utf-8"><script>
    let ctx, stream, source, node, running = false, generation = 0;
    // A stop waiting for the buffer the processor still holds (`hexStop`), and its end, which a
    // new start waits for.
    let flushed = null, stopping = null;
    const post = (m) => webkit.messageHandlers.hex.postMessage(m);
    const release = (s, c) => {
      if (s) s.getTracks().forEach((t) => t.stop());
      if (c) c.close().catch(() => {});
    };
    const audio = { channelCount: 1, echoCancellation: false, noiseSuppression: false, autoGainControl: false };
    // iOS gives the audio session to other sounds (an alarm, a call): WebKit then interrupts or suspends the
    // context and mutes the track, may end it, and may send no more sound after it, whatever it says.
    function check(cause) {
      if (!running || !ctx) return;
      const t = stream && stream.getAudioTracks()[0];
      if (ctx.state === "running" && t && !t.muted && t.readyState !== "ended") return;
      post({ type: "lost", cause: cause + ", context " + ctx.state });
    }
    async function hexStart() {
      while (stopping) await stopping;
      if (running) return;
      running = true;
      // A hexStop while this start waits makes it stale: it releases what it opened instead of going on.
      const start = ++generation;
      const stale = () => start !== generation;
      let s = null, c = null;
      try {
        s = await navigator.mediaDevices.getUserMedia({ audio });
        if (stale()) return release(s);
        c = new AudioContext({ sampleRate: 16000 });
        await c.resume();
        if (stale()) return release(s, c);
        stream = s;
        ctx = c;
        source = ctx.createMediaStreamSource(stream);
        const bufferFrames = 1024;
        node = ctx.createScriptProcessor(bufferFrames, 1, 1);
        node.onaudioprocess = (event) => {
          if (!running && !flushed) return;
          const input = event.inputBuffer.getChannelData(0);
          const pcm = new Int16Array(input.length);
          for (let i = 0; i < input.length; i++) {
            const s = Math.max(-1, Math.min(1, input[i]));
            pcm[i] = s < 0 ? s * 0x8000 : s * 0x7fff;
          }
          const bytes = new Uint8Array(pcm.buffer);
          let binary = "";
          for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
          post({ type: "pcm", data: btoa(binary) });
          if (flushed) flushed();
        };
        source.connect(node);
        node.connect(ctx.destination);
        const track = stream.getAudioTracks()[0];
        track.onmute = () => check("mute");
        track.onended = () => check("ended");
        c.onstatechange = () => check("statechange");
        post({ type: "started", rate: ctx.sampleRate });
        check("start");  // lost before anything listened
      } catch (error) {
        if (stale()) return release(s, c);
        running = false;
        // What it opened before taking it on; hexStop releases what it took.
        if (s !== stream) release(s, c);
        post({ type: "error", message: (error && (error.name + ": " + error.message)) || String(error) });
      }
    }
    // The processor hands audio over 1,024 samples at a time (64 ms), so at a stop it still holds the end of
    // what was said before the tap: the stop waits for that buffer (at most 250 ms, for a context that went
    // quiet) before it lets the microphone go.
    async function hexStop(discardBuffer = false) {
      generation++;
      const wasRunning = running;
      running = false;
      if (flushed) flushed();
      let done = () => {};
      if (wasRunning) stopping = new Promise((resolve) => (done = resolve));
      if (!discardBuffer && wasRunning && node && ctx && ctx.state === "running") {
        await new Promise((resolve) => {
          const timer = setTimeout(() => flushed && flushed(), 250);
          flushed = () => { clearTimeout(timer); flushed = null; resolve(); };
        });
      }
      try { node && node.disconnect(); source && source.disconnect(); } catch (e) {}
      if (stream) stream.getTracks().forEach((t) => t.stop());
      if (ctx) { try { await ctx.close(); } catch (e) {} }
      ctx = stream = source = node = null;
      post({ type: "stopped" });
      if (wasRunning) stopping = null;
      done();
    }
    </script>
    """
}

private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
  weak var target: WKScriptMessageHandler?

  init(_ target: WKScriptMessageHandler) { self.target = target }

  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    target?.userContentController(controller, didReceive: message)
  }
}
