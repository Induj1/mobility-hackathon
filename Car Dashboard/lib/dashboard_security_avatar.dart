import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'ota_config.dart';
import 'ui_feedback.dart';

String _avatarLiveUrl(String backendUrl) {
  final base = backendUrl.trim().replaceAll(RegExp(r'/+$'), '');
  return '$base/avatar/live';
}

/// Resolves root-relative `/avatar/...` calls and adds **ngrok** headers on
/// same-origin requests so sub-fetches return JSON (not HTML interstitials).
String _miaRelativeUrlFixScript(String backendOrigin) {
  final o = jsonEncode(backendOrigin);
  final ua = jsonEncode(
    kNgrokJsonHeaders['User-Agent'] ?? 'Mobility/1.0 (Trustchain-compatible)',
  );
  return '''
(function(){
  var o = $o;
  var ua = $ua;
  if (window.__miaMobilityRelativeUrlFix) return;
  window.__miaMobilityRelativeUrlFix = true;
  window.MOBILITY_BACKEND_ORIGIN = o;
  function absPath(u) {
    if (typeof u !== 'string' || !u.startsWith('/')) return u;
    return o + u;
  }
  function isOurBackendUrl(urlStr) {
    return typeof urlStr === 'string' && urlStr.indexOf(o) === 0;
  }
  function mergeMiaFetchInit(init) {
    init = init ? Object.assign({}, init) : {};
    var headers = new Headers(init.headers || {});
    if (!headers.has('ngrok-skip-browser-warning')) {
      headers.set('ngrok-skip-browser-warning', 'true');
    }
    if (!headers.has('Accept')) {
      headers.set('Accept', 'application/json');
    }
    try {
      if (!headers.has('User-Agent')) {
        headers.set('User-Agent', ua);
      }
    } catch (e2) {}
    init.headers = headers;
    return init;
  }
  var origFetch = window.fetch;
  window.fetch = function(input, init) {
    var resolved = input;
    if (typeof input === 'string') {
      resolved = absPath(input);
    } else if (input != null && typeof input === 'object' && typeof input.url === 'string') {
      var nu = absPath(input.url);
      if (nu !== input.url) resolved = new Request(nu, input);
    }
    var urlStr = typeof resolved === 'string' ? resolved : (resolved && resolved.url) || '';
    if (isOurBackendUrl(urlStr)) {
      init = mergeMiaFetchInit(init);
    }
    return origFetch.call(this, resolved, init);
  };
  var origXhrOpen = XMLHttpRequest.prototype.open;
  XMLHttpRequest.prototype.open = function(method, url) {
    var u = typeof url === 'string' ? url : '';
    if (u.startsWith('/')) u = o + u;
    this._miaMobilityUrl = u || '';
    var rest = Array.prototype.slice.call(arguments, 2);
    return origXhrOpen.apply(this, [method, u].concat(rest));
  };
  var origXhrSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.send = function(body) {
    try {
      var u = this._miaMobilityUrl || '';
      if (u.indexOf(o) === 0) {
        this.setRequestHeader('ngrok-skip-browser-warning', 'true');
        this.setRequestHeader('Accept', 'application/json');
      }
    } catch (e) {}
    return origXhrSend.call(this, body);
  };
})();
''';
}

/// Mia (Mythos) avatar: small **WebView** (`/avatar/live`) — Azure Speech / WebRTC
/// runs **inside** this view only. Placed top-right by the dashboard `Stack`.
/// `security_alert` → JS `mythosSpeak`.
class DashboardSecurityAvatar extends StatefulWidget {
  const DashboardSecurityAvatar({
    super.key,
    required this.backendUrl,
    required this.securityAlertTick,
    required this.securityAlertReason,
  });

  final String backendUrl;
  final int securityAlertTick;
  final String? securityAlertReason;

  @override
  State<DashboardSecurityAvatar> createState() =>
      _DashboardSecurityAvatarState();
}

class _DashboardSecurityAvatarState extends State<DashboardSecurityAvatar>
    with SingleTickerProviderStateMixin {
  late final WebViewController _mythosWebView;
  bool _mythosReady = false;
  bool _pollDisposed = false;
  int _lastHandledTick = 0;

  late final AnimationController _pulseController;
  Timer? _pulseStopTimer;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    final base = widget.backendUrl.trim();
    final uri =
        base.isEmpty ? null : Uri.parse(_avatarLiveUrl(widget.backendUrl));

    _mythosWebView = kIsWeb
        ? WebViewController()
        : WebViewController(
            onPermissionRequest: (WebViewPermissionRequest request) {
              unawaited(request.grant());
            },
          );
    if (!kIsWeb) {
      _mythosWebView
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              unawaited(_injectMiaRelativeUrlFix());
            },
            onPageFinished: (_) {
              unawaited(_injectMiaRelativeUrlFix());
              _schedulePollMythosReady();
            },
          ),
        );
      unawaited(_mythosWebView.setBackgroundColor(const Color(0xFF13151A)));
    }
    if (uri != null) {
      // webview_flutter_web: non-empty headers force XHR + HTML injected as
      // `data:` — document has no HTTP origin, so `fetch('/avatar/...')`
      // throws before any post-load script. Use a plain navigation on web.
      final headers = kIsWeb
          ? const <String, String>{}
          : Map<String, String>.from(kNgrokJsonHeaders);
      final load = _mythosWebView.loadRequest(uri, headers: headers);
      if (kIsWeb) {
        unawaited(
          load.then((_) async {
            if (!mounted || _pollDisposed) return;
            await _injectMiaRelativeUrlFix();
            _schedulePollMythosReady();
          }),
        );
      } else {
        unawaited(load);
      }
    }
  }

  Future<void> _injectMiaRelativeUrlFix() async {
    if (!mounted || _pollDisposed) return;
    final origin = Uri.tryParse(widget.backendUrl.trim())?.origin;
    if (origin == null || origin.isEmpty) return;
    try {
      await _mythosWebView
          .runJavaScript(_miaRelativeUrlFixScript(origin));
    } catch (_) {}
  }

  void _schedulePollMythosReady() {
    if (!mounted || _pollDisposed) return;
    unawaited(_pollMythosReady());
  }

  Future<void> _pollMythosReady() async {
    if (!mounted || _pollDisposed) return;
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted || _pollDisposed) return;
    try {
      final result = await _mythosWebView.runJavaScriptReturningResult(
        'window.mythosReady === true ? "yes" : "no"',
      );
      if (!mounted || _pollDisposed) return;
      if (result.toString().contains('yes')) {
        setState(() => _mythosReady = true);
      } else {
        _schedulePollMythosReady();
      }
    } catch (_) {
      if (!kIsWeb && mounted && !_pollDisposed) {
        _schedulePollMythosReady();
      }
    }
  }

  Future<void> _mythosSpeak(String text) async {
    if (!_mythosReady) return;
    try {
      await _mythosWebView
          .runJavaScript('window.mythosSpeak(${jsonEncode(text)})');
    } catch (_) {}
  }

  void _startSpeakingPulse() {
    _pulseStopTimer?.cancel();
    if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
    _pulseStopTimer = Timer(const Duration(seconds: 14), () {
      if (!mounted) return;
      _pulseController.stop();
      _pulseController.reset();
      setState(() {});
    });
  }

  Future<void> _handleSecurityAlert() async {
    unawaited(UiFeedback.securityAlert());
    _startSpeakingPulse();
    final raw = widget.securityAlertReason?.trim();
    final reason = (raw == null || raw.isEmpty)
        ? 'Security threat detected'
        : raw;
    await _mythosSpeak(
      'Warning! $reason. Firmware update has been blocked.',
    );
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant DashboardSecurityAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.securityAlertTick != oldWidget.securityAlertTick &&
        widget.securityAlertTick > 0 &&
        widget.securityAlertTick != _lastHandledTick) {
      _lastHandledTick = widget.securityAlertTick;
      unawaited(_handleSecurityAlert());
    }
  }

  @override
  void dispose() {
    _pollDisposed = true;
    _pulseStopTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final t = _pulseController.isAnimating ? _pulseController.value : 0.0;
        final pulse = 0.55 + 0.45 * t;
        final borderColor = _pulseController.isAnimating
            ? Color.lerp(Colors.redAccent, Colors.deepOrange, t)!
            : Colors.blueAccent.withValues(alpha: 0.55);
        final width = _pulseController.isAnimating ? 2.0 + 2.5 * pulse : 1.5;
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: width),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: _pulseController.isAnimating ? 18 * pulse : 10,
                offset: const Offset(0, 4),
              ),
              if (_pulseController.isAnimating)
                BoxShadow(
                  color: Colors.red.withValues(alpha: 0.2 * pulse),
                  blurRadius: 14 * pulse,
                ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: child,
          ),
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF13151A)),
          Positioned.fill(
            child: WebViewWidget(controller: _mythosWebView),
          ),
        ],
      ),
    );
  }
}
