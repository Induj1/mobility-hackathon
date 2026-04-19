from fastapi import APIRouter
from fastapi.responses import HTMLResponse
from events import get_events, get_stats
from ws_manager import manager
from nfc_state import has_pending, get_pending
from telemetry_state import get_telemetry

router = APIRouter(prefix="/dashboard")

DASHBOARD_HTML = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<title>OTA SECURITY COMMAND CENTER</title>
<style>
@import url('https://fonts.googleapis.com/css2?family=Share+Tech+Mono&family=Orbitron:wght@700;900&display=swap');

:root {
  --green:  #00ff41;
  --red:    #ff0040;
  --blue:   #00d4ff;
  --orange: #ff8c00;
  --dim:    rgba(0,255,65,0.15);
}

* { margin:0; padding:0; box-sizing:border-box; }

body {
  background: #030a06;
  background-image:
    linear-gradient(rgba(0,255,65,.04) 1px, transparent 1px),
    linear-gradient(90deg, rgba(0,255,65,.04) 1px, transparent 1px);
  background-size: 44px 44px;
  color: var(--green);
  font-family: 'Share Tech Mono', monospace;
  height: 100vh;
  overflow: hidden;
  display: flex;
  flex-direction: column;
}

/* scanlines */
body::after {
  content:''; position:fixed; inset:0;
  background: repeating-linear-gradient(0deg,transparent,transparent 3px,rgba(0,0,0,.08) 3px,rgba(0,0,0,.08) 4px);
  pointer-events:none; z-index:9999;
}

/* flash */
#flash { position:fixed; inset:0; pointer-events:none; z-index:9998; opacity:0; }
@keyframes flashAnim { 0%{opacity:.2} 100%{opacity:0} }

/* ── HEADER ─────────────────────────────────────── */
header {
  flex-shrink: 0;
  display: flex; align-items: center; justify-content: space-between;
  padding: 0 28px;
  height: 56px;
  border-bottom: 1px solid rgba(0,255,65,.3);
  background: linear-gradient(90deg,#000 0%,#050f07 50%,#000 100%);
}

.logo {
  font-family: 'Orbitron', monospace;
  font-size: 15px; font-weight: 900;
  letter-spacing: 5px;
  color: var(--green);
  text-shadow: 0 0 20px rgba(0,255,65,.6), 0 0 40px rgba(0,255,65,.2);
  animation: glitch 6s infinite;
}
@keyframes glitch {
  0%,85%,100%{ text-shadow:0 0 20px rgba(0,255,65,.6),0 0 40px rgba(0,255,65,.2) }
  86%{ text-shadow: 3px 0 #ff0040,-3px 0 #00d4ff, 0 0 20px rgba(0,255,65,.6) }
  87%{ text-shadow:-3px 0 #ff0040, 3px 0 #00d4ff, 0 0 20px rgba(0,255,65,.6) }
  88%{ text-shadow: 3px 0 #ff0040, 0 0 20px rgba(0,255,65,.6) }
}

.hdr-right { display:flex; gap:20px; align-items:center; }

#clock {
  font-size: 13px; letter-spacing: 3px;
  color: rgba(0,255,65,.5);
}

.pill {
  display: flex; align-items: center; gap: 7px;
  padding: 5px 14px;
  border-radius: 2px;
  font-size: 11px; letter-spacing: 2px;
  border: 1px solid currentColor;
}
.pill.live  { color:var(--green); border-color:rgba(0,255,65,.4); }
.pill.online  { color:var(--green); border-color:rgba(0,255,65,.4); }
.pill.offline { color:var(--red);   border-color:rgba(255,0,64,.4); }
.pill-dot { width:7px; height:7px; border-radius:50%; background:currentColor; box-shadow:0 0 6px currentColor; animation:blink 1.2s infinite; }
@keyframes blink{0%,100%{opacity:1}50%{opacity:.2}}

/* ── BODY ────────────────────────────────────────── */
.body {
  flex: 1;
  display: grid;
  grid-template-columns: 260px 1fr 340px;
  min-height: 0;
}

/* ── LEFT PANEL ──────────────────────────────────── */
.left {
  border-right: 1px solid rgba(0,255,65,.15);
  padding: 20px 16px;
  display: flex; flex-direction: column; gap: 10px;
  overflow-y: auto;
  background: rgba(0,255,65,.01);
}
.left::-webkit-scrollbar { width:3px; }
.left::-webkit-scrollbar-thumb { background:var(--dim); }

.panel-title {
  font-family: 'Orbitron', monospace;
  font-size: 9px; letter-spacing: 4px;
  color: rgba(0,255,65,.4);
  text-transform: uppercase;
  padding-bottom: 6px;
  border-bottom: 1px solid rgba(0,255,65,.1);
}

/* attack button */
.abtn {
  position: relative;
  width: 100%;
  background: transparent;
  border: none;
  padding: 0;
  cursor: pointer;
  text-align: left;
  margin-top: 2px;
}
.abtn-inner {
  display: flex; flex-direction: column;
  padding: 10px 14px 10px 18px;
  border: 1px solid rgba(255,0,64,.3);
  border-left: 3px solid var(--red);
  background: rgba(255,0,64,.04);
  transition: all .15s;
}
.abtn:hover .abtn-inner {
  background: rgba(255,0,64,.1);
  border-color: rgba(255,0,64,.7);
  box-shadow: 0 0 20px rgba(255,0,64,.2), inset 0 0 20px rgba(255,0,64,.05);
}
.abtn:disabled .abtn-inner {
  opacity: .3; cursor: not-allowed;
}
.abtn-label {
  font-family: 'Share Tech Mono', monospace;
  font-size: 12px; letter-spacing: 1.5px;
  color: var(--red);
}
.abtn-sub {
  font-size: 10px; color: rgba(255,255,255,.3);
  margin-top: 3px; letter-spacing: .5px;
}

/* green variant */
.abtn.safe .abtn-inner { border-left-color:var(--green); border-color:rgba(0,255,65,.3); background:rgba(0,255,65,.04); }
.abtn.safe:hover .abtn-inner { background:rgba(0,255,65,.1); border-color:rgba(0,255,65,.7); box-shadow:0 0 20px rgba(0,255,65,.2); }
.abtn.safe .abtn-label { color:var(--green); }

/* dim variant */
.abtn.dim .abtn-inner { border-left-color:rgba(0,255,65,.3); border-color:rgba(0,255,65,.1); background:transparent; }
.abtn.dim .abtn-label { color:rgba(0,255,65,.35); font-size:11px; }
.abtn.dim:hover .abtn-inner { background:rgba(0,255,65,.05); }

/* auto-fire button */
.auto-btn {
  width:100%;
  background: transparent;
  border: 2px solid var(--red);
  color: var(--red);
  font-family: 'Orbitron', monospace;
  font-size: 11px; letter-spacing: 3px;
  padding: 13px;
  cursor: pointer;
  transition: all .2s;
  text-transform: uppercase;
}
.auto-btn:hover { background:rgba(255,0,64,.12); box-shadow:0 0 24px rgba(255,0,64,.4); }
.auto-btn.running {
  border-color: var(--orange); color: var(--orange);
  animation: pulse-btn 1s infinite;
}
@keyframes pulse-btn { 0%,100%{box-shadow:0 0 8px rgba(255,140,0,.3)} 50%{box-shadow:0 0 28px rgba(255,140,0,.7)} }
.auto-btn:disabled { opacity:.3; cursor:not-allowed; }

hr { border:none; border-top:1px solid rgba(0,255,65,.1); margin:4px 0; }

/* ── RIGHT PANEL ─────────────────────────────────── */
.right {
  display: flex; flex-direction: column;
  min-height: 0;
  padding: 18px 22px 0;
  gap: 14px;
}

/* stats row */
.stats {
  display: grid;
  grid-template-columns: repeat(4,1fr);
  gap: 12px;
  flex-shrink: 0;
}
.scard {
  background: rgba(0,255,65,.03);
  border: 1px solid rgba(0,255,65,.12);
  padding: 12px 16px;
  position: relative;
  overflow: hidden;
}
.scard::before {
  content:'';
  position:absolute; top:0; left:0; right:0; height:2px;
  background: var(--card-color, var(--green));
  box-shadow: 0 0 10px var(--card-color, var(--green));
}
.scard-num {
  font-family: 'Orbitron', monospace;
  font-size: 36px; font-weight: 900; line-height: 1;
  color: var(--card-color, var(--green));
  text-shadow: 0 0 20px var(--card-color, var(--green));
  transition: all .3s;
}
.scard-lbl { font-size: 9px; letter-spacing: 2px; color:rgba(0,255,65,.4); margin-top:4px; }
@keyframes bump { 0%,100%{transform:scale(1)} 40%{transform:scale(1.25)} }
.bumping { animation: bump .3s ease; }

/* threat bar */
.threat-bar-wrap {
  flex-shrink: 0;
  display: flex; align-items: center; gap: 12px;
}
.threat-label { font-size:10px; letter-spacing:3px; color:rgba(0,255,65,.4); white-space:nowrap; }
.threat-bar {
  flex:1; height:4px;
  background: rgba(0,255,65,.1);
  border-radius:2px;
  overflow:hidden;
}
.threat-fill {
  height:100%; border-radius:2px;
  transition: width .8s ease, background .8s ease;
  box-shadow: 0 0 8px currentColor;
}
#threat-val { font-family:'Orbitron',monospace; font-size:11px; letter-spacing:2px; min-width:80px; text-align:right; }

/* last event hero */
.hero {
  flex-shrink: 0;
  padding: 12px 16px;
  border: 1px solid rgba(0,255,65,.15);
  background: rgba(0,255,65,.02);
  display: none;
}
.hero.visible { display:block; }
.hero-lbl { font-size:9px; letter-spacing:3px; color:rgba(0,255,65,.4); margin-bottom:6px; }
.hero-body { display:flex; align-items:center; gap:14px; }
.hero-badge {
  font-family:'Orbitron',monospace;
  font-size:11px; letter-spacing:2px;
  padding:5px 14px; border-radius:2px; font-weight:700;
}
.hero-badge.blocked { background:rgba(255,0,64,.15); color:var(--red);   border:1px solid rgba(255,0,64,.4); }
.hero-badge.passed  { background:rgba(0,255,65,.15); color:var(--green); border:1px solid rgba(0,255,65,.4); }
.hero-text { font-size:13px; color:#e0e0e0; }
.hero-reason { font-size:11px; color:rgba(255,255,255,.4); margin-top:3px; }

/* feed */
.feed-wrap {
  flex:1; overflow:hidden;
  display:flex; flex-direction:column;
  padding-bottom: 16px;
}
.feed-title { font-size:9px; letter-spacing:3px; color:rgba(0,255,65,.4); margin-bottom:8px; flex-shrink:0; }
.feed {
  flex:1; overflow-y:auto;
  display:flex; flex-direction:column;
  gap:3px;
}
.feed::-webkit-scrollbar{width:3px}
.feed::-webkit-scrollbar-track{background:transparent}
.feed::-webkit-scrollbar-thumb{background:rgba(0,255,65,.2)}

.ev {
  display:grid;
  grid-template-columns: 72px 100px 140px 1fr;
  gap:12px; align-items:center;
  padding:8px 14px;
  border-left:2px solid transparent;
  font-size:11px;
  transition:background .1s;
}
.ev:hover { background:rgba(255,255,255,.02); }
.ev.blocked      { border-left-color:var(--red);    background:rgba(255,0,64,.04); }
.ev.passed       { border-left-color:var(--green);  background:rgba(0,255,65,.04); }
.ev.intercepted  { border-left-color:var(--orange); background:rgba(255,140,0,.06); }
@keyframes slideIn { from{opacity:0;transform:translateX(-10px)} to{opacity:1;transform:translateX(0)} }
.ev-new { animation:slideIn .35s ease; }
.ev-time  { color:rgba(0,255,65,.4); }
.ev-badge { font-size:10px; letter-spacing:1px; padding:2px 8px; text-align:center; border-radius:1px; }
.b-blocked     { background:rgba(255,0,64,.15);  color:var(--red);    border:1px solid rgba(255,0,64,.4); }
.b-passed      { background:rgba(0,255,65,.15);  color:var(--green);  border:1px solid rgba(0,255,65,.3); }
.b-intercepted { background:rgba(255,140,0,.15); color:var(--orange); border:1px solid rgba(255,140,0,.4); }
.ev-dev   { color:rgba(0,212,255,.6); font-size:10px; }
.ev-rsn   { color:rgba(255,255,255,.5); }

.empty-feed { flex:1; display:flex; align-items:center; justify-content:center; color:rgba(0,255,65,.2); letter-spacing:5px; font-size:12px; }

/* intercept button */
.intercept-btn {
  width: 100%;
  background: transparent;
  border: 2px solid var(--red);
  color: var(--red);
  font-family: 'Orbitron', monospace;
  font-size: 11px; letter-spacing: 2px;
  padding: 15px;
  cursor: pointer;
  transition: all .2s;
  text-transform: uppercase;
}
.intercept-btn:hover { background:rgba(255,0,64,.1); box-shadow:0 0 24px rgba(255,0,64,.35); }
.intercept-btn.active {
  background: rgba(255,0,64,.15);
  border-color: var(--red);
  color: var(--red);
  box-shadow: 0 0 30px rgba(255,0,64,.5), inset 0 0 20px rgba(255,0,64,.1);
  animation: intercept-pulse 1s infinite;
}
@keyframes intercept-pulse { 0%,100%{box-shadow:0 0 20px rgba(255,0,64,.4)} 50%{box-shadow:0 0 50px rgba(255,0,64,.8)} }

/* intercepted flash overlay */
#intercept-flash {
  position: fixed; inset: 0;
  display: flex; align-items: center; justify-content: center;
  background: rgba(255,0,64,.08);
  pointer-events: none; z-index: 9997; opacity: 0;
}
#intercept-flash-inner {
  font-family: 'Orbitron', monospace;
  font-size: 48px; font-weight: 900;
  color: var(--red);
  letter-spacing: 6px;
  text-shadow: 0 0 40px rgba(255,0,64,.9), 0 0 80px rgba(255,0,64,.4);
  text-align: center;
}
#intercept-flash-inner span { display:block; font-size:18px; letter-spacing:4px; margin-top:8px; color:rgba(255,0,64,.7); }
@keyframes interceptAnim { 0%{opacity:0;transform:scale(.8)} 15%{opacity:1;transform:scale(1.05)} 80%{opacity:1} 100%{opacity:0;transform:scale(1)} }

.door-btn {
  background: transparent;
  border: 1px solid rgba(255,140,0,.4);
  border-left: 2px solid var(--orange);
  color: var(--orange);
  font-family: 'Share Tech Mono', monospace;
  font-size: 10px; letter-spacing: 1.5px;
  padding: 8px 4px;
  cursor: pointer;
  transition: all .15s;
}
.door-btn:hover { background:rgba(255,140,0,.1); box-shadow:0 0 12px rgba(255,140,0,.3); }
.door-btn:disabled { opacity:.3; cursor:not-allowed; }
.door-btn.reset { border-left-color:var(--green); border-color:rgba(0,255,65,.4); color:var(--green); }
.door-btn.reset:hover { background:rgba(0,255,65,.08); box-shadow:0 0 12px rgba(0,255,65,.2); }
.door-btn.active { background:rgba(255,140,0,.18); box-shadow:0 0 18px rgba(255,140,0,.5); }

/* vehicle control buttons */
.vbtn {
  background: transparent;
  border: 1px solid rgba(0,212,255,.3);
  border-left: 2px solid var(--blue);
  color: var(--blue);
  font-family: 'Share Tech Mono', monospace;
  font-size: 10px; letter-spacing: 1.5px;
  padding: 8px 4px;
  cursor: pointer;
  transition: all .15s;
  white-space: nowrap;
}
.vbtn:hover { background:rgba(0,212,255,.1); box-shadow:0 0 12px rgba(0,212,255,.3); }
.vbtn.active { background:rgba(0,212,255,.18); box-shadow:0 0 18px rgba(0,212,255,.5); }
.vbtn.red  { border-left-color:var(--red);  border-color:rgba(255,0,64,.3);   color:var(--red); }
.vbtn.red:hover  { background:rgba(255,0,64,.1); }
.vbtn.green { border-left-color:var(--green); border-color:rgba(0,255,65,.3); color:var(--green); }
.vbtn.green:hover { background:rgba(0,255,65,.08); }
.vbtn.orange { border-left-color:var(--orange); border-color:rgba(255,140,0,.3); color:var(--orange); }
.vbtn.orange:hover { background:rgba(255,140,0,.08); }
.temp-display {
  text-align:center; font-family:'Orbitron',monospace;
  font-size:16px; letter-spacing:2px; color:var(--blue);
  padding:4px 0;
}
</style>
</head>
<body>
<div id="flash"></div>
<div id="intercept-flash">
  <div id="intercept-flash-inner">&#9889; INTERCEPTED<span>PAYLOAD SWAPPED — MALICIOUS FIRMWARE INJECTED</span></div>
</div>

<header>
  <div class="logo" style="display:flex;align-items:center;gap:16px;">
    <img src="/static/logo.png" style="height:28px;width:auto;display:block;opacity:.85;filter:brightness(0) invert(1);" alt="Mythos">
    <span style="color:rgba(0,255,65,.25);font-size:12px;">|</span>
    &#9760; OTA SECURITY COMMAND CENTER
  </div>
  <div class="hdr-right">
    <span id="clock"></span>
    <a href="/blockchain/explorer" target="_blank" style="font-family:'Share Tech Mono',monospace;font-size:10px;letter-spacing:2px;color:rgba(0,212,255,.6);border:1px solid rgba(0,212,255,.25);padding:5px 12px;text-decoration:none;" title="Open Blockchain Explorer">&#9741; LEDGER</a>
    <div id="tablet-pill" class="pill offline">
      <div class="pill-dot"></div>
      <span id="tablet-lbl">NO TABLET</span>
    </div>
    <div class="pill live">
      <div class="pill-dot"></div>
      LIVE
    </div>
  </div>
</header>

<div class="body">

  <!-- LEFT: Attack Console -->
  <div class="left">
    <div class="panel-title">&#9889; Attack Console</div>

    <button class="intercept-btn" id="intercept-btn" onclick="toggleIntercept()">
      &#9654;&#9654; ENABLE MITM INTERCEPT
    </button>
    <div id="intercept-sub" style="font-size:10px;color:rgba(255,0,64,.4);padding:0 4px;letter-spacing:.5px;">
      Hijacks legitimate panel pushes
    </div>

    <hr>

    <button class="abtn" id="btn-tampered" onclick="sim('tampered_firmware')">
      <div class="abtn-inner">
        <div class="abtn-label">INJECT TAMPERED FIRMWARE</div>
        <div class="abtn-sub">Corrupt binary → SHA-256 mismatch</div>
      </div>
    </button>

    <button class="abtn" id="btn-rogue" onclick="sim('rogue_signature')">
      <div class="abtn-inner">
        <div class="abtn-label">FORGE SIGNATURE</div>
        <div class="abtn-sub">Unknown key → Ed25519 invalid</div>
      </div>
    </button>

    
    <button class="abtn" id="btn-pq" onclick="sim('pq_signature_forged')">
      <div class="abtn-inner">
        <div class="abtn-label">FORGE PQ SIGNATURE</div>
        <div class="abtn-sub">CRYSTALS-Dilithium check fails</div>
      </div>
    </button>
    <hr>

    <button class="abtn safe" id="btn-legit" onclick="sim('legitimate')">
      <div class="abtn-inner">
        <div class="abtn-label">LEGITIMATE UPDATE</div>
        <div class="abtn-sub">Valid firmware → all checks pass</div>
      </div>
    </button>

    <hr>

    <button class="auto-btn" id="auto-btn" onclick="toggleAuto()">&#9889;&nbsp; AUTO-FIRE MODE</button>
    <div style="font-size:10px;color:rgba(255,0,64,.4);margin-top:4px;letter-spacing:.5px;padding:0 4px">
      Fires random attacks every 2–5s
    </div>

    <hr>

    <button class="abtn dim" onclick="clearLog()">
      <div class="abtn-inner"><div class="abtn-label">CLEAR LOG</div></div>
    </button>

    <hr>

    <!-- NFC status -->
    <div id="nfc-status-wrap" style="display:none;padding:10px 14px;border:1px solid rgba(255,140,0,.4);border-left:3px solid var(--orange);background:rgba(255,140,0,.06);animation:pulse-btn 1s infinite;">
      <div style="font-size:9px;letter-spacing:2px;color:rgba(255,140,0,.6);margin-bottom:4px;">&#128279; NFC REQUIRED</div>
      <div id="nfc-status-text" style="font-size:11px;color:var(--orange);letter-spacing:1px;">AWAITING KEYCARD SCAN</div>
      <div id="nfc-scenario-text" style="font-size:9px;color:rgba(255,140,0,.5);margin-top:3px;"></div>
    </div>
    <div id="nfc-locked-wrap" style="display:none;padding:8px 14px;border:1px solid rgba(0,212,255,.3);border-left:3px solid var(--blue);background:rgba(0,212,255,.04);">
      <div style="font-size:9px;letter-spacing:2px;color:rgba(0,212,255,.5);margin-bottom:2px;">&#128274; VEHICLE</div>
      <div id="nfc-lock-text" style="font-size:11px;color:var(--blue);letter-spacing:1px;">CAR LOCKED</div>
    </div>
  </div>

  <!-- RIGHT: Main panel -->
  <div class="right">

    <!-- Stats -->
    <div class="stats">
      <div class="scard" style="--card-color:var(--blue)">
        <div class="scard-num" id="s-total">0</div>
        <div class="scard-lbl">TOTAL EVENTS</div>
      </div>
      <div class="scard" style="--card-color:var(--red)">
        <div class="scard-num" id="s-blocked">0</div>
        <div class="scard-lbl">ATTACKS BLOCKED</div>
      </div>
      <div class="scard" style="--card-color:var(--green)">
        <div class="scard-num" id="s-installed">0</div>
        <div class="scard-lbl">UPDATES INSTALLED</div>
      </div>
      <div class="scard" style="--card-color:var(--orange)">
        <div class="scard-num" id="s-threat" style="font-size:20px;padding-top:8px">NONE</div>
        <div class="scard-lbl">THREAT LEVEL</div>
      </div>
    </div>

    <!-- Threat bar -->
    <div class="threat-bar-wrap">
      <span class="threat-label">THREAT</span>
      <div class="threat-bar"><div class="threat-fill" id="tbar" style="width:0%;background:var(--green)"></div></div>
      <span id="threat-val" style="color:var(--green)">NONE</span>
    </div>

    <!-- Last event hero -->
    <div class="hero" id="hero">
      <div class="hero-lbl">LAST EVENT</div>
      <div class="hero-body">
        <span class="hero-badge" id="hero-badge">—</span>
        <div>
          <div class="hero-text" id="hero-text">—</div>
          <div class="hero-reason" id="hero-reason"></div>
        </div>
      </div>
    </div>

    <!-- Feed -->
    <div class="feed-wrap">
      <div class="feed-title">&#9654; LIVE THREAT FEED</div>
      <div class="feed" id="feed">
        <div class="empty-feed">[ AWAITING EVENTS ]</div>
      </div>
    </div>

  </div>

  <!-- RIGHT: Vehicle Access Panel -->
  <div style="border-left:1px solid rgba(0,255,65,.15);padding:20px 14px;display:flex;flex-direction:column;gap:10px;background:rgba(0,255,65,.01);overflow-y:auto;">
    <div class="panel-title">&#9632; VEHICLE ACCESS</div>

    <div id="car-img-wrap" style="width:100%;border:1px solid rgba(0,255,65,.2);overflow:hidden;background:#000;position:relative;flex-shrink:0;">
      <img id="car-img" src="/static/normal.jpeg" style="width:100%;height:auto;display:block;opacity:.9;"/>
      <div id="car-status" style="position:absolute;bottom:6px;left:8px;font-size:9px;letter-spacing:2px;color:rgba(0,255,65,.6);">NOMINAL</div>
    </div>

    <div style="display:grid;grid-template-columns:1fr 1fr;gap:6px;flex-shrink:0;">
      <button class="door-btn" onclick="openDoor('front-left')">FRONT LEFT</button>
      <button class="door-btn" onclick="openDoor('front-right')">FRONT RIGHT</button>
      <button class="door-btn" onclick="openDoor('back-left')">BACK LEFT</button>
      <button class="door-btn" onclick="openDoor('back-right')">BACK RIGHT</button>
      <button class="door-btn" onclick="openDoor('boot')">BOOT</button>
      <button class="door-btn" onclick="openDoor('engine')">ENGINE</button>
      <button class="door-btn reset" onclick="openDoor('normal')">&#9654; RESET</button>
    </div>

    <hr style="margin:2px 0;flex-shrink:0;">

    <!-- Lock / Unlock -->
    <div class="panel-title" style="flex-shrink:0;">&#128274; LOCKS</div>
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:6px;flex-shrink:0;">
      <button class="vbtn red"   onclick="vehicleCmd('lock.set',{locked:true})">&#128274; LOCK</button>
      <button class="vbtn green" onclick="vehicleCmd('lock.set',{locked:false})">&#128275; UNLOCK</button>
    </div>

    <hr style="margin:2px 0;flex-shrink:0;">

    <!-- Climate -->
    <div class="panel-title" style="flex-shrink:0;">&#10052; CLIMATE</div>
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:6px;flex-shrink:0;">
      <button class="vbtn green" onclick="setClimate(true)">AC ON</button>
      <button class="vbtn red"   onclick="setClimate(false)">AC OFF</button>
    </div>
    <div style="display:flex;align-items:center;gap:6px;flex-shrink:0;">
      <button class="vbtn" style="flex:1" onclick="adjustTemp(-1)">&#9660; TEMP</button>
      <div class="temp-display" id="temp-display">22°C</div>
      <button class="vbtn" style="flex:1" onclick="adjustTemp(+1)">&#9650; TEMP</button>
    </div>

    <hr style="margin:6px 0;flex-shrink:0;">

    <div class="panel-title">&#9632; PAYLOAD INTERCEPT</div>

    <div style="display:flex;flex-direction:column;gap:6px;">
      <div style="font-size:9px;letter-spacing:2px;color:rgba(0,255,65,.4);">ORIGINAL SHA-256</div>
      <div id="hash-orig" style="font-family:'Share Tech Mono',monospace;font-size:9px;color:rgba(0,255,65,.7);background:rgba(0,255,65,.04);border:1px solid rgba(0,255,65,.12);padding:8px 10px;border-radius:2px;word-break:break-all;line-height:1.6;">—</div>
    </div>

    <div id="hash-inject-wrap" style="display:flex;flex-direction:column;gap:6px;opacity:.3;transition:opacity .4s;">
      <div style="font-size:9px;letter-spacing:2px;color:rgba(255,0,64,.6);">INJECTED SHA-256</div>
      <div id="hash-inject" style="font-family:'Share Tech Mono',monospace;font-size:9px;color:rgba(255,0,64,.9);background:rgba(255,0,64,.06);border:1px solid rgba(255,0,64,.2);padding:8px 10px;border-radius:2px;word-break:break-all;line-height:1.6;">—</div>
    </div>

    <div id="hash-mismatch-badge" style="display:none;text-align:center;font-family:'Orbitron',monospace;font-size:9px;letter-spacing:2px;color:var(--red);border:1px solid rgba(255,0,64,.4);padding:8px;background:rgba(255,0,64,.08);animation:intercept-pulse 1s infinite;">
      &#9889; HASH MISMATCH INJECTED
    </div>
  </div>

</div>

<script>
let autoRunning = false;
let intercepting = false;

// Load hashes
async function loadHashes() {
  try {
    const res = await fetch('/corporate/api/package');
    const d = await res.json();
    document.getElementById('hash-orig').textContent   = d.hash_sha256;
    document.getElementById('hash-inject').textContent = d.tampered_hash_sha256;
  } catch(_) {}
}
loadHashes();

function updateHashPanel() {
  document.getElementById('hash-inject-wrap').style.opacity    = intercepting ? '1' : '.3';
  document.getElementById('hash-mismatch-badge').style.display = intercepting ? 'block' : 'none';
}

async function toggleIntercept(){
  const btn = document.getElementById('intercept-btn');
  const sub = document.getElementById('intercept-sub');
  intercepting = !intercepting;
  await fetch('/demo/intercept/' + (intercepting ? 'on' : 'off'), {method:'POST'});
  if(intercepting){
    btn.innerHTML = '&#9646;&#9646; MITM ACTIVE — INTERCEPTING';
    btn.classList.add('active');
    sub.textContent = 'All legitimate pushes will be hijacked';
    sub.style.color = 'rgba(255,0,64,.7)';
  } else {
    btn.innerHTML = '&#9654;&#9654; ENABLE MITM INTERCEPT';
    btn.classList.remove('active');
    sub.textContent = 'Hijacks legitimate panel pushes';
    sub.style.color = 'rgba(255,0,64,.4)';
  }
  updateHashPanel();
}

function flashIntercept(){
  const el = document.getElementById('intercept-flash');
  el.style.animation = 'none'; void el.offsetWidth;
  el.style.animation = 'interceptAnim 2s ease forwards';
}

let prev = {total:0,blocked:0,installed:0};
let lastCount = 0;

setInterval(()=>{
  document.getElementById('clock').textContent =
    new Date().toLocaleTimeString('en-GB',{hour12:false}) + ' UTC';
},1000);

function flash(color){
  const el=document.getElementById('flash');
  el.style.background = color==='red'?'#ff0040':'#00ff41';
  el.style.animation='none'; void el.offsetWidth;
  el.style.animation='flashAnim .5s ease forwards';
}

function bump(id){
  const el=document.getElementById(id);
  el.classList.remove('bumping'); void el.offsetWidth; el.classList.add('bumping');
  setTimeout(()=>el.classList.remove('bumping'),300);
}

async function sim(s){
  await fetch('/demo/simulate/'+s,{method:'POST'});
  flash(s==='legitimate'?'green':'red');
}

async function toggleAuto(){
  const btn=document.getElementById('auto-btn');
  if(!autoRunning){
    await fetch('/demo/auto/start',{method:'POST'});
    autoRunning=true;
    btn.innerHTML='&#9646;&#9646;&nbsp; STOP AUTO-FIRE';
    btn.classList.add('running');
  } else {
    await fetch('/demo/auto/stop',{method:'POST'});
    autoRunning=false;
    btn.innerHTML='&#9889;&nbsp; AUTO-FIRE MODE';
    btn.classList.remove('running');
  }
}

async function clearLog(){
  await fetch('/demo/clear',{method:'POST'});
  lastCount=0;
}

const doorLabels = {'front-left':'FL DOOR OPEN','front-right':'FR DOOR OPEN','back-left':'BL DOOR OPEN','normal':'NOMINAL'};
async function openDoor(door){
  await fetch('/demo/car-door/'+door,{method:'POST'});
  document.getElementById('car-img').src = '/static/'+door+'.jpeg';
  document.getElementById('car-status').textContent = doorLabels[door]||door.toUpperCase();
  document.getElementById('car-status').style.color = door==='normal'?'rgba(0,255,65,.6)':'rgba(255,140,0,.9)';
  document.querySelectorAll('.door-btn').forEach(b=>b.classList.remove('active'));
  if(door!=='normal'){
    const btns=[...document.querySelectorAll('.door-btn')];
    const match=btns.find(b=>b.textContent.toLowerCase().replace(' ','')===door.replace('-',''));
    if(match) match.classList.add('active');
  }
  flash(door==='normal'?'green':'red');
}

function threatConfig(blocked,total){
  if(!total) return {label:'NONE',  pct:0,   color:'var(--green)'};
  const r=blocked/total;
  if(r>.7) return {label:'CRITICAL',pct:100, color:'var(--red)'};
  if(r>.4) return {label:'HIGH',    pct:70,  color:'#ff4400'};
  if(r>.1) return {label:'ELEVATED',pct:40,  color:'var(--orange)'};
  return      {label:'LOW',     pct:15,  color:'var(--green)'};
}

function setButtons(enabled){
  ['btn-tampered','btn-rogue','btn-downgrade','btn-pq','btn-legit'].forEach(id=>{
    const b=document.getElementById(id);
    if(b){ b.disabled=!enabled; }
  });
  const ab=document.getElementById('auto-btn');
  if(ab && !autoRunning) ab.disabled=!enabled;
}

async function refresh(){
  try {
    const [er,sr]=await Promise.all([fetch('/dashboard/api/events'),fetch('/dashboard/api/stats')]);
    const events=await er.json(), stats=await sr.json();

    // NFC / lock status
    const nfcWrap = document.getElementById('nfc-status-wrap');
    const lockWrap = document.getElementById('nfc-locked-wrap');
    if (stats.nfc_pending) {
      nfcWrap.style.display = 'block';
      document.getElementById('nfc-status-text').textContent = 'AWAITING KEYCARD SCAN';
      document.getElementById('nfc-scenario-text').textContent = stats.nfc_pending_scenario || '';
    } else {
      nfcWrap.style.display = 'none';
    }
    lockWrap.style.display = stats.car_locked ? 'block' : 'none';
    document.getElementById('nfc-lock-text').textContent = stats.car_locked ? 'CAR LOCKED' : 'CAR UNLOCKED';
    document.getElementById('nfc-lock-text').style.color = stats.car_locked ? 'var(--red)' : 'var(--green)';

    // tablet badge
    const t=stats.connected_tablets||0;
    const pill=document.getElementById('tablet-pill');
    pill.className='pill '+(t>0?'online':'offline');
    document.getElementById('tablet-lbl').textContent=
      t>0?`${t} TABLET${t>1?'S':''} ONLINE`:'NO TABLET';
    setButtons(t>0);

    // stats
    if(stats.total!==prev.total)         bump('s-total');
    if(stats.blocked!==prev.blocked)     bump('s-blocked');
    if(stats.installed!==prev.installed) bump('s-installed');
    prev={...stats};
    document.getElementById('s-total').textContent    = stats.total;
    document.getElementById('s-blocked').textContent  = stats.blocked;
    document.getElementById('s-installed').textContent= stats.installed;

    // threat
    const tc=threatConfig(stats.blocked,stats.total);
    document.getElementById('s-threat').textContent=tc.label;
    document.getElementById('s-threat').style.color=tc.color;
    document.getElementById('threat-val').textContent=tc.label;
    document.getElementById('threat-val').style.color=tc.color;
    const tbar=document.getElementById('tbar');
    tbar.style.width=tc.pct+'%'; tbar.style.background=tc.color; tbar.style.color=tc.color;

    // hero
    const hero=document.getElementById('hero');
    if(events.length){
      const e=events[0];
      const blocked=e.result==='BLOCKED';
      hero.classList.add('visible');
      const hb=document.getElementById('hero-badge');
      hb.textContent=e.result;
      hb.className='hero-badge '+(blocked?'blocked':'passed');
      document.getElementById('hero-text').textContent=`${e.scenario} — ${e.device_id}`;
      document.getElementById('hero-reason').textContent=e.reason||'Installed successfully';
    }

    // feed
    const feed=document.getElementById('feed');
    if(!events.length){
      feed.innerHTML='<div class="empty-feed">[ AWAITING EVENTS ]</div>';
      lastCount=0; return;
    }
    const newCount=events.length-lastCount;
    if(newCount>0 && lastCount>0){
      const newest=events[0];
      if(newest.result==='INTERCEPTED') flashIntercept();
    }
    feed.innerHTML=events.map((e,i)=>{
      const isNew=i<newCount&&lastCount>0;
      const t2=new Date(e.timestamp).toLocaleTimeString('en-GB',{hour12:false});
      const bl=e.result==='BLOCKED';
      const ic=e.result==='INTERCEPTED';
      const cls=ic?'intercepted':bl?'blocked':'passed';
      const badgeCls=ic?'b-intercepted':bl?'b-blocked':'b-passed';
      return `<div class="ev ${cls}${isNew?' ev-new':''}">
        <span class="ev-time">${t2}</span>
        <span class="ev-badge ${badgeCls}">${e.result}</span>
        <span class="ev-dev">${e.device_id}</span>
        <span class="ev-rsn">${e.reason||'Installed successfully'}</span>
      </div>`;
    }).join('');
    lastCount=events.length;
  } catch(_){}
}

const VID = 'VH-001';

async function vehicleCmd(type, payload={}) {
  await fetch(`/api/vehicles/${VID}/commands`, {
    method: 'POST',
    headers: {'Content-Type':'application/json'},
    body: JSON.stringify({type, payload}),
  });
  flash(type.startsWith('lock') ? 'red' : 'green');
}

let currentTemp = 22;
async function setClimate(on, defrostFront, defrostRear) {
  const body = {};
  if (on !== null && on !== undefined) body.on = on;
  if (defrostFront) body.defrost_front = true;
  if (defrostRear)  body.defrost_rear  = true;
  await fetch(`/api/vehicles/${VID}/climate`, {
    method: 'POST',
    headers: {'Content-Type':'application/json'},
    body: JSON.stringify(body),
  });
  flash('green');
}

async function adjustTemp(delta) {
  currentTemp = Math.min(30, Math.max(16, currentTemp + delta));
  document.getElementById('temp-display').textContent = currentTemp + '°C';
  await fetch(`/api/vehicles/${VID}/climate`, {
    method: 'POST',
    headers: {'Content-Type':'application/json'},
    body: JSON.stringify({target_temp_c: currentTemp}),
  });
}


refresh();
setInterval(refresh,1000);
</script>
</body>
</html>"""

@router.get("/", response_class=HTMLResponse)
def dashboard():
    return DASHBOARD_HTML

@router.get("/api/events")
def api_events():
    return get_events()

@router.get("/api/stats")
def api_stats():
    stats = get_stats()
    stats["connected_tablets"] = len(manager.active)
    pending = get_pending()
    stats["nfc_pending"] = has_pending()
    stats["nfc_pending_scenario"] = pending.get("scenario_id") if pending else None
    stats["car_locked"] = get_telemetry()["locks"]["locked"]
    return stats

