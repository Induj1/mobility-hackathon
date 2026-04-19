from fastapi import APIRouter
from fastapi.responses import HTMLResponse
from packages import PACKAGES
from ws_manager import manager
from intercept import is_intercepting
from events import log_event
from blockchain import get_recent_blocks, status as blockchain_status

router = APIRouter(prefix="/corporate")

CORPORATE_HTML = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Mythos — Firmware Deployment Portal</title>
<style>
@import url('https://fonts.googleapis.com/css2?family=Inter:wght@300;400;500;600;700;800&display=swap');

* { margin:0; padding:0; box-sizing:border-box; }

body {
  font-family: 'Inter', sans-serif;
  background: #060d18;
  color: #e2e8f0;
  min-height: 100vh;
  display: flex;
  flex-direction: column;
}

/* ── HEADER ── */
header {
  background: #080f1e;
  border-bottom: 1px solid rgba(255,255,255,.07);
  padding: 0 56px;
  height: 70px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-shrink: 0;
}

.logo {
  display: flex;
  align-items: center;
  gap: 16px;
}

.logo-divider {
  width: 1px; height: 20px;
  background: rgba(255,255,255,.12);
  margin: 0 4px;
}

.logo-product {
  font-size: 14px;
  font-weight: 400;
  color: rgba(255,255,255,.4);
}

.status-pill {
  display: flex;
  align-items: center;
  gap: 8px;
  padding: 8px 20px;
  border-radius: 100px;
  font-size: 13px;
  font-weight: 600;
  border: 1.5px solid;
  transition: all .3s;
}

.status-pill.online  { background: rgba(34,197,94,.08);  border-color: rgba(34,197,94,.4);  color: #4ade80; }
.status-pill.offline { background: rgba(239,68,68,.08);  border-color: rgba(239,68,68,.35); color: #f87171; }

.status-dot {
  width: 7px; height: 7px;
  border-radius: 50%;
  background: currentColor;
  animation: blink 1.6s infinite;
}
@keyframes blink { 0%,100%{opacity:1} 50%{opacity:.3} }

/* ── NAV STRIP ── */
.nav-strip {
  background: #0a1428;
  border-bottom: 1px solid rgba(255,255,255,.06);
  padding: 0 56px;
  height: 44px;
  display: flex;
  align-items: center;
  gap: 32px;
}

.nav-item {
  font-size: 12px;
  font-weight: 600;
  letter-spacing: 1.5px;
  text-transform: uppercase;
  color: rgba(255,255,255,.28);
}

.nav-item.active {
  color: #93c5fd;
  border-bottom: 2px solid #3b82f6;
  padding-bottom: 2px;
}

/* ── MAIN ── */
main {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 48px 56px;
}

.container {
  width: 100%;
  max-width: 860px;
  display: flex;
  flex-direction: column;
  gap: 24px;
}

/* ── SECTION LABEL ── */
.section-label {
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 3px;
  text-transform: uppercase;
  color: rgba(255,255,255,.25);
  margin-bottom: 2px;
}

/* ── DEVICE CARD ── */
.device-card {
  background: #0d1a2e;
  border: 1px solid rgba(255,255,255,.08);
  border-radius: 16px;
  padding: 32px 36px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 24px;
}

.device-left { display: flex; flex-direction: column; gap: 6px; }

.device-id {
  font-size: 28px;
  font-weight: 800;
  color: #f1f5f9;
  letter-spacing: -0.5px;
}

.device-desc {
  font-size: 15px;
  font-weight: 400;
  color: rgba(255,255,255,.4);
}

.device-tags {
  display: flex;
  gap: 8px;
  margin-top: 4px;
}

.tag {
  font-size: 11px;
  font-weight: 600;
  letter-spacing: 1px;
  text-transform: uppercase;
  padding: 4px 12px;
  border-radius: 6px;
  background: rgba(255,255,255,.05);
  color: rgba(255,255,255,.45);
  border: 1px solid rgba(255,255,255,.1);
}

.version-block {
  text-align: center;
  background: rgba(59,130,246,.1);
  border: 1.5px solid rgba(59,130,246,.3);
  border-radius: 14px;
  padding: 22px 36px;
  flex-shrink: 0;
}

.version-block-label {
  font-size: 10px;
  font-weight: 700;
  letter-spacing: 3px;
  text-transform: uppercase;
  color: #60a5fa;
  margin-bottom: 6px;
}

.version-block-num {
  font-size: 38px;
  font-weight: 800;
  color: #93c5fd;
  letter-spacing: -1px;
}

/* ── PACKAGE CARD ── */
.package-card {
  background: #0d1a2e;
  border: 1px solid rgba(255,255,255,.08);
  border-radius: 16px;
  overflow: hidden;
}

.package-header {
  background: #0f2040;
  border-bottom: 1px solid rgba(255,255,255,.07);
  padding: 24px 36px;
  display: flex;
  align-items: center;
  justify-content: space-between;
}

.package-title {
  font-size: 22px;
  font-weight: 700;
  color: #f1f5f9;
  letter-spacing: -0.3px;
}

.package-subtitle {
  font-size: 14px;
  font-weight: 400;
  color: rgba(255,255,255,.35);
  margin-top: 3px;
}

.package-badge {
  background: rgba(34,197,94,.15);
  color: #4ade80;
  border: 1px solid rgba(34,197,94,.35);
  font-size: 12px;
  font-weight: 700;
  letter-spacing: 1.5px;
  text-transform: uppercase;
  padding: 7px 18px;
  border-radius: 8px;
}

.package-body {
  padding: 32px 36px;
  display: flex;
  flex-direction: column;
  gap: 28px;
}

.meta-row {
  display: flex;
  gap: 12px;
  flex-wrap: wrap;
}

.meta-item {
  display: flex;
  align-items: center;
  gap: 8px;
  background: rgba(255,255,255,.04);
  border: 1px solid rgba(255,255,255,.09);
  border-radius: 8px;
  padding: 10px 18px;
  font-size: 14px;
  font-weight: 500;
  color: rgba(255,255,255,.6);
}

.meta-icon {
  width: 16px; height: 16px;
  opacity: .4;
}

/* changelog */
.changelog { display: flex; flex-direction: column; gap: 10px; }

.changelog-heading {
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 2.5px;
  text-transform: uppercase;
  color: rgba(255,255,255,.25);
  margin-bottom: 4px;
}

.changelog-row {
  display: flex;
  align-items: flex-start;
  gap: 14px;
  padding: 14px 18px;
  background: rgba(59,130,246,.06);
  border-left: 3px solid #3b82f6;
  border-radius: 0 8px 8px 0;
  font-size: 15px;
  font-weight: 500;
  color: rgba(255,255,255,.7);
  line-height: 1.5;
}

/* divider */
.divider { height: 1px; background: rgba(255,255,255,.06); }

/* status bar */
#status-bar {
  padding: 16px 22px;
  border-radius: 10px;
  font-size: 15px;
  font-weight: 500;
  display: none;
  align-items: center;
  gap: 10px;
  border: 1.5px solid;
}
#status-bar.show { display: flex; }
#status-bar.ok  { background: rgba(34,197,94,.08);  border-color: rgba(34,197,94,.35); color: #4ade80; }
#status-bar.err { background: rgba(239,68,68,.08);  border-color: rgba(239,68,68,.35); color: #f87171; }

/* push button */
#push-btn {
  width: 100%;
  padding: 20px;
  background: #1d4ed8;
  border: none;
  border-radius: 12px;
  color: #fff;
  font-family: 'Inter', sans-serif;
  font-size: 16px;
  font-weight: 700;
  letter-spacing: 0.5px;
  cursor: pointer;
  transition: all .2s;
}

#push-btn:hover:not(:disabled) {
  background: #2563eb;
  transform: translateY(-1px);
  box-shadow: 0 8px 32px rgba(29,78,216,.4);
}

#push-btn:disabled {
  background: rgba(255,255,255,.08);
  color: rgba(255,255,255,.25);
  cursor: not-allowed;
  transform: none;
  box-shadow: none;
}

#push-btn.sending { background: #0369a1; }
#push-btn.success { background: #15803d; }

/* ── ALERT BANNER ── */
#alert-banner {
  display: none;
  align-items: center;
  gap: 16px;
  background: rgba(239,68,68,.08);
  border: 2px solid rgba(239,68,68,.5);
  border-radius: 14px;
  padding: 20px 28px;
  animation: alertPulse 1.5s ease infinite;
}
#alert-banner.show { display: flex; }
@keyframes alertPulse { 0%,100%{box-shadow:0 0 0 rgba(239,68,68,0)} 50%{box-shadow:0 0 24px rgba(239,68,68,.25)} }

.alert-icon {
  width: 44px; height: 44px;
  background: rgba(239,68,68,.2);
  border: 1.5px solid rgba(239,68,68,.5);
  border-radius: 50%;
  display: flex; align-items: center; justify-content: center;
  flex-shrink: 0;
}
.alert-icon svg { width: 22px; height: 22px; fill: #f87171; }

.alert-body { flex: 1; }
.alert-title { font-size: 18px; font-weight: 800; color: #fca5a5; letter-spacing: -0.2px; }
.alert-sub   { font-size: 14px; font-weight: 400; color: rgba(248,113,113,.7); margin-top: 3px; }

.alert-time {
  font-size: 12px; font-weight: 600;
  color: #f87171; letter-spacing: 1px;
  text-transform: uppercase;
  flex-shrink: 0;
}

/* ── CRYPTO SECTION ── */
.crypto-card {
  background: #0d1a2e;
  border: 1px solid rgba(255,255,255,.08);
  border-radius: 16px;
  overflow: hidden;
}

.crypto-header {
  padding: 20px 36px;
  background: rgba(255,255,255,.03);
  border-bottom: 1px solid rgba(255,255,255,.07);
  display: flex;
  align-items: center;
  justify-content: space-between;
}

.crypto-title {
  font-size: 13px;
  font-weight: 700;
  letter-spacing: 2px;
  text-transform: uppercase;
  color: rgba(255,255,255,.4);
}

.crypto-badges { display: flex; gap: 8px; }

.crypto-badge {
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 1px;
  text-transform: uppercase;
  padding: 5px 12px;
  border-radius: 6px;
  border: 1.5px solid;
}
.crypto-badge.blue  { background: rgba(59,130,246,.1);  border-color: rgba(59,130,246,.3);  color: #93c5fd; }
.crypto-badge.green { background: rgba(34,197,94,.1);   border-color: rgba(34,197,94,.3);   color: #4ade80; }
.crypto-badge.slate { background: rgba(255,255,255,.05); border-color: rgba(255,255,255,.12); color: rgba(255,255,255,.4); }

.crypto-body {
  padding: 28px 36px;
  display: flex;
  flex-direction: column;
  gap: 20px;
}

.crypto-row { display: flex; flex-direction: column; gap: 6px; }

.crypto-label {
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 2px;
  text-transform: uppercase;
  color: rgba(255,255,255,.25);
}

.crypto-value {
  font-family: 'Courier New', monospace;
  font-size: 13px;
  font-weight: 600;
  color: #93c5fd;
  background: rgba(59,130,246,.06);
  border: 1px solid rgba(59,130,246,.2);
  border-radius: 8px;
  padding: 12px 16px;
  word-break: break-all;
  letter-spacing: 0.5px;
}

/* ── FOOTER ── */
footer {
  background: #080f1e;
  border-top: 1px solid rgba(255,255,255,.07);
  padding: 18px 56px;
  display: flex;
  align-items: center;
  justify-content: space-between;
}

.footer-left {
  font-size: 13px;
  color: rgba(255,255,255,.2);
}

.footer-right {
  font-size: 12px;
  font-weight: 600;
  letter-spacing: 1px;
  color: rgba(255,255,255,.15);
  text-transform: uppercase;
}
</style>
</head>
<body>

<!-- Header -->
<header>
  <div class="logo">
    <img src="/static/logo.png" style="height:38px;width:auto;display:block;" alt="Mythos">
    <div class="logo-divider"></div>
    <div class="logo-product">Firmware Deployment Portal</div>
  </div>
  <div id="status-pill" class="status-pill offline">
    <div class="status-dot"></div>
    <span id="status-pill-text">Checking connection...</span>
  </div>
</header>

<!-- Nav strip -->
<div class="nav-strip">
  <div class="nav-item active">Deployment</div>
  <div class="nav-item">Audit Log</div>
  <div class="nav-item">Device Registry</div>
  <div class="nav-item">Settings</div>
</div>

<!-- Main -->
<main>
  <div class="container">

    <!-- Device -->
    <div>
      <div class="section-label">Target Device</div>
      <div class="device-card">
        <div class="device-left">
          <div class="device-id">ECU-001</div>
          <div class="device-desc">Infotainment Control Unit — Primary Display</div>
          <div class="device-tags">
            <div class="tag">Infotainment</div>
            <div class="tag">CAN Bus</div>
            <div class="tag">Production</div>
          </div>
        </div>
        <div class="version-block">
          <div class="version-block-label">Installed Version</div>
          <div class="version-block-num">v1.0.0</div>
        </div>
      </div>
    </div>

    <!-- Package -->
    <div>
      <div class="section-label">Firmware Package</div>
      <div class="package-card">

        <div class="package-header">
          <div>
            <div class="package-title">Firmware Release 2.0.0</div>
            <div class="package-subtitle">Stable Channel &nbsp;·&nbsp; April 2026 &nbsp;·&nbsp; Cryptographically Signed</div>
          </div>
          <div class="package-badge">Approved</div>
        </div>

        <div class="package-body">

          <div class="meta-row">
            <div class="meta-item">
              <svg class="meta-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M21 15v4a2 2 0 01-2 2H5a2 2 0 01-2-2v-4"/><polyline points="17 8 12 3 7 8"/><line x1="12" y1="3" x2="12" y2="15"/></svg>
              100 KB
            </div>
            <div class="meta-item">
              <svg class="meta-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="4" width="18" height="18" rx="2" ry="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>
              17 April 2026
            </div>
            <div class="meta-item">
              <svg class="meta-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="11" width="18" height="11" rx="2" ry="2"/><path d="M7 11V7a5 5 0 0110 0v4"/></svg>
              Ed25519 Signed
            </div>
            <div class="meta-item">
              <svg class="meta-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="20 6 9 17 4 12"/></svg>
              SHA-256 Verified
            </div>
          </div>

          <div class="divider"></div>

          <div class="changelog">
            <div class="changelog-heading">Release Notes</div>
            <div class="changelog-row">Critical security patch for CAN bus authentication protocol</div>
            <div class="changelog-row">Improved OTA pipeline throughput and connection reliability</div>
            <div class="changelog-row">Anti-rollback enforcement hardened at firmware level</div>
          </div>

          <div class="divider"></div>

          <div id="status-bar"></div>

          <button id="push-btn" onclick="pushUpdate()" disabled>
            Deploy Firmware v2.0.0 to ECU-001
          </button>

        </div>
      </div>
    </div>

    <!-- Alert Banner -->
    <div id="alert-banner">
      <div class="alert-icon">
        <svg viewBox="0 0 24 24"><path d="M12 9v4m0 4h.01M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z"/></svg>
      </div>
      <div class="alert-body">
        <div class="alert-title">Security Threat Detected on ECU-001</div>
        <div class="alert-sub" id="alert-sub">Firmware update was blocked by on-device validator</div>
      </div>
      <div class="alert-time" id="alert-time"></div>
    </div>

    <!-- Cryptographic Fingerprint -->
    <div>
      <div class="section-label">Cryptographic Integrity</div>
      <div class="crypto-card">
        <div class="crypto-header">
          <div class="crypto-title">End-to-End Verification</div>
          <div class="crypto-badges">
            <div class="crypto-badge blue">Ed25519</div>
            <div class="crypto-badge green">SHA-256</div>
            <div class="crypto-badge slate">TLS 1.3</div>
          </div>
        </div>
        <div class="crypto-body">
          <div class="crypto-row">
            <div class="crypto-label">SHA-256 Hash</div>
            <div class="crypto-value" id="hash-value">Loading...</div>
          </div>
          <div class="crypto-row">
            <div class="crypto-label">Ed25519 Signature</div>
            <div class="crypto-value" id="sig-value">Loading...</div>
          </div>
        </div>
      </div>
    </div>

  </div>
</main>

<!-- Footer -->
<footer>
  <div class="footer-left">Mythos Inc. &nbsp;·&nbsp; Authorized Personnel Only &nbsp;·&nbsp; All actions are logged and audited</div>
  <div class="footer-right">Secure OTA Portal v3.1</div>
</footer>

<script>
async function pushUpdate() {
  const btn = document.getElementById('push-btn');
  const bar = document.getElementById('status-bar');
  btn.disabled = true;
  btn.classList.add('sending');
  btn.textContent = 'Transmitting...';
  bar.className = 'status-bar';

  try {
    const res = await fetch('/corporate/push', { method: 'POST' });
    const data = await res.json();
    btn.classList.remove('sending');

    if (data.intercepted) {
      btn.textContent = 'Deploy Firmware v2.0.0 to ECU-001';
      bar.className = 'status-bar show err';
      bar.textContent = 'Transmission sent — awaiting device validation response';
    } else {
      btn.classList.add('success');
      btn.textContent = 'Deployment Successful';
      bar.className = 'status-bar show ok';
      bar.textContent = 'Firmware v2.0.0 transmitted securely to ECU-001';
      setTimeout(() => {
        btn.classList.remove('success');
        btn.textContent = 'Deploy Firmware v2.0.0 to ECU-001';
      }, 3000);
    }
  } catch(e) {
    btn.textContent = 'Deploy Firmware v2.0.0 to ECU-001';
    bar.className = 'status-bar show err';
    bar.textContent = 'Connection error — verify backend is reachable';
  }

  btn.disabled = false;
  setTimeout(() => { bar.className = 'status-bar'; }, 5000);
}

async function refreshStatus() {
  try {
    const res = await fetch('/dashboard/api/stats');
    const data = await res.json();
    const online = (data.connected_tablets || 0) > 0;
    const pill = document.getElementById('status-pill');
    const text = document.getElementById('status-pill-text');
    pill.className = 'status-pill ' + (online ? 'online' : 'offline');
    text.textContent = online ? `${data.connected_tablets} Device Connected` : 'No Device Connected';
    document.getElementById('push-btn').disabled = !online;
  } catch(_) {}
}

refreshStatus();
setInterval(refreshStatus, 2000);

// Load crypto fingerprint
async function loadCrypto() {
  try {
    const res = await fetch('/corporate/api/package');
    const d = await res.json();
    document.getElementById('hash-value').textContent = d.hash_sha256;
    document.getElementById('sig-value').textContent = d.signature_ed25519;
    window._tamperedHash = d.tampered_hash_sha256;
  } catch(_) {}
}
loadCrypto();

// Poll for security alerts
let lastAlertTime = null;
let lastPushTime  = null;

async function pollAlerts() {
  try {
    const res = await fetch('/corporate/api/alerts');
    const alerts = await res.json();
    if (!alerts.length) return;
    const latest = alerts[0];
    const ts = latest.timestamp;
    if (ts !== lastAlertTime && lastPushTime && ts >= lastPushTime) {
      lastAlertTime = ts;

      // Show alert banner
      const reason = latest.reason || 'Firmware update was blocked by on-device validator';
      document.getElementById('alert-sub').textContent  = reason;
      document.getElementById('alert-time').textContent = new Date(ts).toLocaleTimeString('en-GB', {hour12:false});
      document.getElementById('alert-banner').classList.add('show');
      setTimeout(() => document.getElementById('alert-banner').classList.remove('show'), 10000);

      // Hash mismatch — flag the crypto section
      const isHashMismatch = reason.toLowerCase().includes('hash') || reason.toLowerCase().includes('tamper');
      const hashEl  = document.getElementById('hash-value');
      const hashRow = document.getElementById('hash-row');
      if (isHashMismatch && hashEl) {
        hashEl.style.background    = 'rgba(239,68,68,.1)';
        hashEl.style.borderColor   = 'rgba(239,68,68,.5)';
        hashEl.style.color         = '#f87171';
        // Insert mismatch badge above hash
        if (!document.getElementById('hash-mismatch-label')) {
          const lbl = document.createElement('div');
          lbl.id = 'hash-mismatch-label';
          lbl.style.cssText = 'font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:#f87171;background:rgba(239,68,68,.1);border:1.5px solid rgba(239,68,68,.4);border-radius:6px;padding:6px 14px;display:inline-block;margin-bottom:6px;';
          lbl.textContent = 'HASH MISMATCH — FIRMWARE TAMPERED IN TRANSIT';
          hashEl.parentNode.insertBefore(lbl, hashEl);
        }
        // Show tampered hash
        if (!document.getElementById('tampered-hash-row') && window._tamperedHash) {
          const wrap = document.createElement('div');
          wrap.id = 'tampered-hash-row';
          wrap.style.cssText = 'display:flex;flex-direction:column;gap:6px;margin-top:8px;';
          wrap.innerHTML = `<div style="font-size:11px;font-weight:700;letter-spacing:2px;text-transform:uppercase;color:#f87171;">RECEIVED (TAMPERED) HASH</div>
            <div style="font-family:'Courier New',monospace;font-size:13px;font-weight:600;color:#f87171;background:rgba(239,68,68,.1);border:1px solid rgba(239,68,68,.4);border-radius:8px;padding:12px 16px;word-break:break-all;letter-spacing:0.5px;">${window._tamperedHash}</div>`;
          hashEl.parentNode.appendChild(wrap);
        }
        setTimeout(() => {
          if (hashEl) {
            hashEl.style.background  = '';
            hashEl.style.borderColor = '';
            hashEl.style.color       = '';
          }
          const lbl = document.getElementById('hash-mismatch-label');
          if (lbl) lbl.remove();
          const tr = document.getElementById('tampered-hash-row');
          if (tr) tr.remove();
        }, 12000);
      }
    }
  } catch(_) {}
}
setInterval(pollAlerts, 1500);

// Ledger panel (blockchain-backed logs)
function ensureLedgerPanel() {
  if (document.getElementById('ledger-panel')) return;
  const panel = document.createElement('div');
  panel.id = 'ledger-panel';
  panel.style.cssText = 'position:fixed;right:18px;bottom:18px;width:390px;max-height:300px;overflow:hidden;background:#0f172a;color:#e2e8f0;border:1px solid #334155;border-radius:12px;box-shadow:0 12px 32px rgba(0,0,0,.35);z-index:9996;';
  panel.innerHTML = `
    <div style="display:flex;justify-content:space-between;align-items:center;padding:10px 12px;border-bottom:1px solid #334155;">
      <div style="font-size:11px;letter-spacing:1.5px;text-transform:uppercase;color:#93c5fd;font-weight:700;">Distributed Ledger Logs</div>
      <div id="ledger-meta" style="font-size:10px;color:#94a3b8;">loading...</div>
    </div>
    <div id="ledger-list" style="max-height:248px;overflow:auto;padding:8px 10px;font-family:Courier New,monospace;font-size:11px;line-height:1.45;">
      <div style="color:#64748b;">Awaiting ledger entries...</div>
    </div>`;
  document.body.appendChild(panel);
}

async function refreshLedgerLogs(){
  ensureLedgerPanel();
  try{
    const [logsRes, statusRes] = await Promise.all([
      fetch('/corporate/api/logs'),
      fetch('/blockchain/status')
    ]);
    const payload = await logsRes.json();
    const status = await statusRes.json();
    const rows = payload.logs || [];
    const list = document.getElementById('ledger-list');
    const meta = document.getElementById('ledger-meta');
    meta.textContent = `height ${status.network_height || 0} | ${status.consensus ? 'consensus' : 'diverged'}`;
    if(!rows.length){
      list.innerHTML = '<div style="color:#64748b;">Awaiting ledger entries...</div>';
      return;
    }
    list.innerHTML = rows.map(r => {
      const tone = r.level === 'error' ? '#fca5a5' : r.level === 'warn' ? '#fcd34d' : '#86efac';
      return `<div style="padding:6px 0;border-bottom:1px dashed #1e293b;">
        <div style="color:#94a3b8;">${new Date(r.timestamp).toLocaleTimeString('en-GB',{hour12:false})}</div>
        <div style="color:${tone};">${r.message}</div>
      </div>`;
    }).join('');
  } catch(_) {}
}
refreshLedgerLogs();
setInterval(refreshLedgerLogs, 2000);

// Track push time
const origPush = pushUpdate;
window.pushUpdate = async function() {
  lastPushTime = new Date().toISOString();
  await origPush();
};
</script>

</body>
</html>"""


@router.get("/", response_class=HTMLResponse)
def corporate_page():
    return CORPORATE_HTML


@router.get("/api/package")
def package_info():
    from crypto import compute_sha256_hex
    pkg = PACKAGES.get("pkg-v2-legit")
    tampered = bytearray(pkg["file_bytes"])
    tampered[200] = (tampered[200] + 0xFF) % 256
    tampered[201] = (tampered[201] + 0xAB) % 256
    tampered[202] = (tampered[202] + 0xCD) % 256
    tampered_hash = compute_sha256_hex(bytes(tampered))
    return {
        "version":               pkg["version"],
        "hash_sha256":           pkg["file_hash_sha256"],
        "signature_ed25519":     pkg["signature_ed25519"],
        "pq_algorithm":          pkg.get("pq_algorithm"),
        "pq_public_key":         pkg.get("pq_public_key"),
        "pq_signature":          pkg.get("pq_signature"),
        "tampered_hash_sha256":  tampered_hash,
        "file_size_bytes":       pkg["file_size_bytes"],
    }


@router.get("/api/alerts")
def alerts():
    from events import get_events
    evts = get_events(20)
    return [e for e in evts if e["result"] == "BLOCKED"]


@router.get("/api/logs")
def corporate_logs():
    rows = []
    for block in get_recent_blocks(30):
        event = block.get("event", {})
        if not event:
            continue
        result = event.get("result", "UNKNOWN")
        level = "success" if result == "PASS" else "error"
        if result == "INTERCEPTED":
            level = "warn"
        rows.append(
            {
                "timestamp": block.get("timestamp"),
                "level": level,
                "message": f"[{result}] {event.get('scenario', 'unknown')} - {event.get('reason', '')} [block:{block.get('hash', '')[:12]}]",
            }
        )
    chain = blockchain_status()
    return {
        "logs": rows,
        "network_height": chain.get("network_height", 0),
        "consensus": chain.get("consensus", False),
    }


@router.post("/push")
def corporate_push():
    pkg = PACKAGES.get("pkg-v2-legit")
    intercepted = is_intercepting()

    if intercepted:
        payload = {
            "type": "update_available",
            "scenario_id": "tampered_firmware",
            "reset_version_to": "1.0.0",
            "package": {
                "package_id":        pkg["package_id"],
                "version":           pkg["version"],
                "release_date":      pkg["release_date"],
                "download_url":      f"/attack/download/tampered/{pkg['package_id']}",
                "file_hash_sha256":  pkg["file_hash_sha256"],
                "signature_ed25519": pkg["signature_ed25519"],
                "pq_algorithm":      pkg["pq_algorithm"],
                "pq_public_key":     pkg["pq_public_key"],
                "pq_signature":      pkg["pq_signature"],
                "changelog":         pkg["changelog"],
                "file_size_bytes":   pkg["file_size_bytes"],
            }
        }
        log_event(
            device_id="ECU-001",
            package_id=pkg["package_id"],
            version=pkg["version"],
            result="INTERCEPTED",
            reason="Legitimate push hijacked by attacker",
            scenario="MITM — tampered_firmware",
        )
    else:
        payload = {
            "type": "update_available",
            "scenario_id": "legitimate",
            "reset_version_to": "1.0.0",
            "package": {
                "package_id":        pkg["package_id"],
                "version":           pkg["version"],
                "release_date":      pkg["release_date"],
                "download_url":      f"/updates/download/{pkg['package_id']}",
                "file_hash_sha256":  pkg["file_hash_sha256"],
                "signature_ed25519": pkg["signature_ed25519"],
                "pq_algorithm":      pkg["pq_algorithm"],
                "pq_public_key":     pkg["pq_public_key"],
                "pq_signature":      pkg["pq_signature"],
                "changelog":         pkg["changelog"],
                "file_size_bytes":   pkg["file_size_bytes"],
            }
        }

    manager.broadcast_sync(payload)
    return {"intercepted": intercepted, "clients": len(manager.active)}
