import os
from fastapi import APIRouter, HTTPException, UploadFile, File, Form
from fastapi.responses import HTMLResponse, Response
from pydantic import BaseModel

router = APIRouter(prefix="/avatar")

SPEECH_KEY    = os.environ.get("SPEECH_KEY", "")
SPEECH_REGION = os.environ.get("SPEECH_REGION", "eastus")
OPENAI_KEY    = os.environ.get("OPENAI_API_KEY", "")

SYSTEM_PROMPT = """You are Mia, an AI security assistant embedded in the TRUSTCHAIN X vehicle firmware security system.
You help monitor and explain OTA (over-the-air) firmware update security for automotive ECUs.
Be concise — 1-3 sentences max. Speak naturally as if talking to a person."""


class ChatRequest(BaseModel):
    message: str


@router.post("/chat")
def avatar_chat(req: ChatRequest):
    import requests as _req
    resp = _req.post(
        "https://api.openai.com/v1/chat/completions",
        headers={"Authorization": f"Bearer {OPENAI_KEY}", "Content-Type": "application/json"},
        json={
            "model": "gpt-4o-mini",
            "messages": [
                {"role": "system", "content": SYSTEM_PROMPT},
                {"role": "user",   "content": req.message},
            ],
            "max_tokens": 120,
        },
        timeout=15,
    )
    if resp.status_code >= 400:
        raise HTTPException(status_code=resp.status_code, detail=resp.text)
    return {"response": resp.json()["choices"][0]["message"]["content"].strip()}


@router.post("/transcribe")
async def avatar_transcribe(audio: UploadFile = File(...), prompt: str = ""):
    import requests as _req
    audio_bytes = await audio.read()
    data: dict = {"model": "whisper-1", "language": "en"}
    if prompt:
        data["prompt"] = prompt
    resp = _req.post(
        "https://api.openai.com/v1/audio/transcriptions",
        headers={"Authorization": f"Bearer {OPENAI_KEY}"},
        files={"file": (audio.filename or "audio.webm", audio_bytes, audio.content_type or "audio/webm")},
        data=data,
    )
    if resp.status_code >= 400:
        raise HTTPException(status_code=resp.status_code, detail=resp.text)
    return {"text": resp.json().get("text", "").strip()}


@router.get("/ice-token")
def ice_token():
    import requests as _req
    url = f"https://{SPEECH_REGION}.tts.speech.microsoft.com/cognitiveservices/avatar/relay/token/v1"
    resp = _req.get(url, headers={"Ocp-Apim-Subscription-Key": SPEECH_KEY})
    if resp.status_code >= 400:
        raise HTTPException(status_code=resp.status_code, detail=resp.text)
    return resp.json()


_LIVE_HTML = """<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, user-scalable=no">
<title>Mia — TRUSTCHAIN X</title>
<style>
* { margin:0; padding:0; box-sizing:border-box; }
html, body {
  width:100%; height:100%;
  background: #0f172a;
  overflow: hidden;
  font-family: monospace;
}
#video-container {
  width: 100%; height: 100%;
  position: relative;
  display: flex; align-items: center; justify-content: center;
}
#avatar-video {
  width: 100%; height: 100%;
  object-fit: cover;
  pointer-events: none;
}
#alert-ring {
  display: none;
  position: absolute; inset: 0;
  border: 3px solid #ef4444;
  box-shadow: 0 0 28px rgba(239,68,68,0.7);
  animation: pulse 1s ease infinite;
  pointer-events: none;
}
#listen-ring {
  display: none;
  position: absolute; inset: 0;
  border: 3px solid #22c55e;
  box-shadow: 0 0 28px rgba(34,197,94,0.6);
  animation: pulse 0.8s ease infinite;
  pointer-events: none;
}
@keyframes pulse { 0%,100%{opacity:1} 50%{opacity:.3} }

#mic-btn {
  position: absolute;
  bottom: 24px; left: 50%;
  transform: translateX(-50%);
  width: 72px; height: 72px;
  border-radius: 50%;
  border: 3px solid rgba(255,255,255,0.25);
  background: rgba(15,23,42,0.9);
  cursor: pointer;
  display: flex; align-items: center; justify-content: center;
  transition: all .2s;
  z-index: 10;
  box-shadow: 0 4px 20px rgba(0,0,0,0.5);
}
#mic-btn:hover { background: rgba(30,58,138,0.95); border-color: #60a5fa; }
#mic-btn.listening { background: rgba(21,128,61,0.95); border-color: #22c55e; box-shadow: 0 0 24px rgba(34,197,94,0.5); }
#mic-btn.thinking  { background: rgba(30,58,138,0.95); border-color: #818cf8; }
#mic-icon { width:32px; height:32px; fill: rgba(255,255,255,0.9); }

#status {
  position: absolute;
  bottom: 108px; left: 50%;
  transform: translateX(-50%);
  font-size: 11px;
  color: rgba(255,255,255,0.6);
  background: rgba(0,0,0,0.55);
  padding: 4px 14px;
  border-radius: 20px;
  white-space: nowrap;
  pointer-events: none;
}
#transcript {
  position: absolute;
  bottom: 140px; left: 50%;
  transform: translateX(-50%);
  font-size: 12px;
  color: #93c5fd;
  background: rgba(0,0,0,0.65);
  padding: 5px 16px;
  border-radius: 20px;
  max-width: 92%;
  text-align: center;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  display: none;
}
#cmd-btn {
  position: absolute;
  bottom: 24px; right: 16px;
  width: 48px; height: 48px;
  border-radius: 50%;
  border: 2px solid rgba(255,255,255,0.2);
  background: rgba(15,23,42,0.9);
  color: rgba(255,255,255,0.7);
  font-size: 18px;
  cursor: pointer;
  display: flex; align-items: center; justify-content: center;
  z-index: 10;
}
#cmd-panel {
  display: none;
  position: absolute;
  bottom: 80px; right: 12px;
  width: 230px;
  background: rgba(10,15,30,0.95);
  border: 1px solid rgba(100,149,237,0.35);
  border-radius: 12px;
  padding: 10px 0 6px;
  z-index: 20;
  max-height: 70vh;
  overflow-y: auto;
}
#cmd-panel.open { display: block; }
.cmd-section {
  font-size: 9px; letter-spacing: 2px;
  color: rgba(100,149,237,0.5);
  padding: 6px 14px 3px;
  text-transform: uppercase;
}
.cmd-item {
  font-size: 11px;
  color: rgba(255,255,255,0.75);
  padding: 5px 14px;
  border-left: 2px solid transparent;
}
.cmd-item:hover { background: rgba(100,149,237,0.1); border-left-color: #6495ed; }
</style>
</head>
<body>
<div id="video-container">
  <video id="avatar-video" autoplay playsinline></video>
  <div id="alert-ring"></div>
  <div id="listen-ring"></div>
  <div id="transcript"></div>
  <div id="status">Connecting...</div>
  <div id="cmd-panel">
    <div class="cmd-section">Doors</div>
    <div class="cmd-item">Open front left door</div>
    <div class="cmd-item">Open front right door</div>
    <div class="cmd-item">Open back left door</div>
    <div class="cmd-item">Open back right door</div>
    <div class="cmd-item">Open boot</div>
    <div class="cmd-item">Open engine hood</div>
    <div class="cmd-item">Close all doors</div>
    <div class="cmd-section">Locks</div>
    <div class="cmd-item">Lock the car</div>
    <div class="cmd-item">Unlock the car</div>
    <div class="cmd-section">Climate</div>
    <div class="cmd-item">AC on</div>
    <div class="cmd-item">AC off</div>
    <div class="cmd-item">Temperature up</div>
    <div class="cmd-item">Temperature down</div>
  </div>
  <button id="cmd-btn" onclick="toggleCmdPanel()" title="Commands">&#9776;</button>
  <button id="mic-btn" onclick="toggleMic()" title="Tap to speak">
    <svg id="mic-icon" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
      <path d="M12 1a4 4 0 0 1 4 4v7a4 4 0 0 1-8 0V5a4 4 0 0 1 4-4zm0 2a2 2 0 0 0-2 2v7a2 2 0 0 0 4 0V5a2 2 0 0 0-2-2zm-1 17.93V23h2v-2.07A8.001 8.001 0 0 0 20 13h-2a6 6 0 0 1-12 0H4a8.001 8.001 0 0 0 7 7.93z"/>
    </svg>
  </button>
</div>

<script src="https://aka.ms/csspeech/jsbrowserpackageraw"></script>
<script>
const SPEECH_KEY    = "INJECT_KEY";
const SPEECH_REGION = "INJECT_REGION";

const videoEl      = document.getElementById('avatar-video');
const statusEl     = document.getElementById('status');
const alertRing    = document.getElementById('alert-ring');
const listenRing   = document.getElementById('listen-ring');
const transcriptEl = document.getElementById('transcript');
const micBtn       = document.getElementById('mic-btn');

let synthesizer = null;
let connected   = false;
let speaking     = false;

function setStatus(msg) {
  statusEl.textContent = msg;
  console.log('[MIA]', msg);
}

function showTranscript(text) {
  transcriptEl.textContent = text;
  transcriptEl.style.display = text ? 'block' : 'none';
}

// ── Avatar connection ─────────────────────────────────────────────────────────

async function connect() {
  setStatus('Fetching relay token...');
  try {
    const iceResp = await fetch('/avatar/ice-token');
    if (!iceResp.ok) throw new Error('ICE token failed: ' + iceResp.status);
    const iceData = await iceResp.json();
    console.log('[MIA] ICE data:', JSON.stringify(iceData));
    const uris     = iceData.Uris || iceData.uris || iceData.urls || iceData.Urls || [];
    const uriArray = Array.isArray(uris) ? uris : [uris];
    const iceServers = uriArray.length > 0
      ? [{ urls: uriArray, username: iceData.Username || iceData.username, credential: iceData.Password || iceData.password }]
      : [{ urls: 'stun:stun.l.google.com:19302' }];

    setStatus('Connecting...');
    const speechConfig = SpeechSDK.SpeechConfig.fromSubscription(SPEECH_KEY, SPEECH_REGION);
    speechConfig.speechSynthesisVoiceName = "en-US-AvaMultilingualNeural";

    const videoFormat  = new SpeechSDK.AvatarVideoFormat();
    videoFormat.width  = 1920;
    videoFormat.height = 1080;

    const avatarConfig = new SpeechSDK.AvatarConfig("Meg", "business", videoFormat);
    avatarConfig.backgroundColor = "#0F172AFF";

    synthesizer = new SpeechSDK.AvatarSynthesizer(speechConfig, avatarConfig);
    synthesizer.avatarEventReceived = (s, e) => {
      console.log('[MIA] avatarEvent:', e.description);
      if (e.description === 'SwitchToSpeaking') {
        speaking = true;
        alertRing.style.display = 'block';
        setStatus('Speaking...');
      } else if (e.description === 'SwitchToIdle' || e.description === 'TurnEnd') {
        onAvatarIdle();
      }
    };

    const peerConnection = new RTCPeerConnection({ iceServers });
    peerConnection.ontrack = (e) => {
      if (e.track.kind === 'video') {
        videoEl.srcObject = e.streams[0];
        videoEl.onloadedmetadata = () => videoEl.play().catch(console.error);
      } else if (e.track.kind === 'audio') {
        const audioEl = document.createElement('audio');
        audioEl.autoplay = true;
        audioEl.srcObject = e.streams[0];
        document.body.appendChild(audioEl);
      }
    };
    peerConnection.addTransceiver('video', { direction: 'sendrecv' });
    peerConnection.addTransceiver('audio', { direction: 'recvonly' }); // recvonly frees mic for getUserMedia

    const result = await synthesizer.startAvatarAsync(peerConnection);
    if (result.reason === SpeechSDK.ResultReason.SynthesizingAudioCompleted) {
      connected = true;
      window.mythosReady = true;
      awake = true;
      setStatus("Say 'Hey Mia'...");
      // speak() callback will call startWakeDetection() when done
      setTimeout(() => speak("Hi, I'm Mia, your vehicle assistant."), 1500);
      setTimeout(() => startWakeDetection(), 3000); // don't rely solely on speak callback
    } else {
      setStatus('Failed — ' + (result.errorDetails || ''));
      console.error('[MIA] startAvatar failed', result.reason, result.errorDetails);
      setTimeout(connect, 8000);
    }
  } catch(err) {
    setStatus('Error: ' + err.message);
    console.error(err);
    setTimeout(connect, 8000);
  }
}

// ── Speak ─────────────────────────────────────────────────────────────────────

function speak(text) {
  if (!synthesizer || !connected) return;
  showTranscript('');
  synthesizer.speakTextAsync(
    text,
    result => {
      console.log('[MIA] speakResult reason=' + result.reason);
      // Fallback: if SwitchToIdle never fires, recover after estimated duration
      const fallbackMs = Math.max(4000, text.length * 55);
      setTimeout(() => { if (speaking) { console.log('[MIA] idle fallback'); onAvatarIdle(); } }, fallbackMs);
    },
    err => {
      console.error('[MIA] speak error', err);
      onAvatarIdle();
    }
  );
}

window.mythosSpeak = speak;
window.mythosReady = false;

function onAvatarIdle() {
  if (!speaking) return; // already handled
  speaking = false;
  alertRing.style.display = 'none';
  if (!listening) {
    setStatus("Say 'Hey Mia'...");
    stopWakeDetection();
    startWakeDetection();
  }
}

// ── Microphone / STT ─────────────────────────────────────────────────────────
// Wake word detection: continuous 3-second Whisper loop (no SpeechRecognition)
// Silence detection: blob-size amplitude proxy (no AudioContext)

let mediaRecorder  = null;
let audioChunks    = [];
let micStream      = null;
let wakeStream     = null;
let listenTimer    = null;
let awake          = false;
let listening      = false;

const LISTEN_MS     = 5000;
const WAKE_SLICE_MS = 2000;  // shorter chunks = less chance wake word falls at boundary

const MIME = ['audio/webm;codecs=opus','audio/webm','audio/ogg','audio/mp4']
  .find(t => MediaRecorder.isTypeSupported(t)) || '';

function isWakeWord(t) {
  const s = t.toLowerCase();
  return s.includes('hey mia') || s.includes('hay mia') || s.includes('hi mia')
      || s.includes('hey mea') || s.includes('hey mya') || s.includes('a mia');
}

// ── Whisper-based wake detection loop ────────────────────────────────────────

let wakeChunkN = 0;

function wakeStatus(msg) {
  if (!listening) setStatus(msg);
  console.log('[WAKE]', msg);
}

async function startWakeDetection() {
  console.log('[WAKE] startWakeDetection — listening:', listening, 'wakeStream:', !!wakeStream);
  if (listening || wakeStream) return;
  wakeStatus('Requesting mic...');
  try {
    wakeStream = await navigator.mediaDevices.getUserMedia({ audio: true, video: false });
    wakeChunkN = 0;
    wakeStatus("Say 'Hey Mia'...");
    console.log('[WAKE] mic OK, tracks:', wakeStream.getTracks().length);
    wakeRecord();
  } catch(e) {
    wakeStatus('Mic error: ' + e.message);
    wakeStream = null;
    setTimeout(startWakeDetection, 4000);
  }
}

function stopWakeDetection() {
  if (wakeStream) { wakeStream.getTracks().forEach(t => t.stop()); wakeStream = null; }
}

function wakeRecord() {
  if (!awake || listening || !wakeStream) {
    console.log('[WAKE] wakeRecord bail — awake:', awake, 'listening:', listening, 'stream:', !!wakeStream);
    return;
  }
  wakeChunkN++;
  const n = wakeChunkN;
  const chunks = [];
  let rec;
  try {
    rec = new MediaRecorder(wakeStream, MIME ? { mimeType: MIME } : {});
  } catch(e) {
    console.error('[WAKE] MediaRecorder create failed:', e);
    stopWakeDetection();
    setTimeout(startWakeDetection, 2000);
    return;
  }
  rec.ondataavailable = e => { if (e.data.size > 0) chunks.push(e.data); };
  rec.onstop = async () => {
    if (!awake || listening) return;
    if (speaking) { setTimeout(wakeRecord, 500); return; } // skip while avatar is speaking
    const blob = new Blob(chunks, { type: MIME || 'audio/webm' });
    console.log('[WAKE] chunk', n, 'size:', blob.size);
    if (blob.size < 1500) { setTimeout(wakeRecord, 50); return; } // skip silent chunks — prevents Whisper hallucinations
    try {
      const form = new FormData();
      form.append('audio', blob, 'audio.webm');
      form.append('prompt', 'Hey Mia');  // biases Whisper toward correct transcription
      const resp = await fetch('/avatar/transcribe', { method: 'POST', body: form });
      const data = await resp.json();
      const text = (data.text || '').trim();
      console.log('[WAKE] Whisper chunk', n, '→', JSON.stringify(text));
      if (text) wakeStatus('Heard: ' + text.slice(0, 40));
      if (isWakeWord(text)) {
        wakeStatus('WAKE WORD!');
        stopWakeDetection();
        triggerListening();
        return;
      }
    } catch(e) { console.warn('[WAKE] Whisper err:', e.message); }
    setTimeout(wakeRecord, 50);
  };
  try {
    rec.start();
    console.log('[WAKE] recording chunk', n, 'mime:', MIME || 'default');
  } catch(e) {
    console.error('[WAKE] rec.start failed:', e);
    stopWakeDetection();
    setTimeout(startWakeDetection, 2000);
    return;
  }
  setTimeout(() => { try { if (rec.state === 'recording') rec.stop(); } catch(_){} }, WAKE_SLICE_MS);
}

// ── Listening mode ────────────────────────────────────────────────────────────

async function triggerListening() {
  if (listening) return;
  listening = true;
  audioChunks = [];
  micBtn.classList.add('listening');
  listenRing.style.display = 'block';
  setStatus('Listening...');
  showTranscript('');

  try {
    micStream = await navigator.mediaDevices.getUserMedia({ audio: true, video: false });
  } catch(e) {
    console.error('[MIA] listen getUserMedia failed:', e);
    listening = false;
    micBtn.classList.remove('listening');
    listenRing.style.display = 'none';
    if (awake) startWakeDetection();
    return;
  }
  if (!listening) { micStream.getTracks().forEach(t => t.stop()); return; }

  mediaRecorder = new MediaRecorder(micStream, MIME ? { mimeType: MIME } : {});
  mediaRecorder.ondataavailable = e => { if (e.data.size > 0) audioChunks.push(e.data); };
  mediaRecorder.onstop = async () => {
    micStream.getTracks().forEach(t => t.stop());
    if (audioChunks.length === 0) { done(); return; }
    await sendToWhisper(new Blob(audioChunks, { type: MIME || 'audio/webm' }));
  };
  mediaRecorder.start(100);
  listenTimer = setTimeout(() => { console.log('[MIA] 5s window done'); stopListening(); }, LISTEN_MS);
}

function done() {
  setStatus("Say 'Hey Mia'...");
  if (awake) startWakeDetection();
}

function toggleMic() { listening ? stopListening() : triggerListening(); }

function stopListening() {
  if (!listening) return;
  listening = false;
  clearTimeout(listenTimer);
  micBtn.classList.remove('listening');
  listenRing.style.display = 'none';
  setStatus('Transcribing...');
  if (mediaRecorder && mediaRecorder.state === 'recording') mediaRecorder.stop();
  else done();
}


async function sendToWhisper(blob) {
  micBtn.classList.add('thinking');
  try {
    const form = new FormData();
    form.append('audio', blob, 'audio.webm');
    const resp = await fetch('/avatar/transcribe', { method: 'POST', body: form });
    const data = await resp.json();
    micBtn.classList.remove('thinking');
    const text = (data.text || '').trim();
    console.log('[MIA] Whisper transcript:', text);
    if (text) { await handleCommand(text); }
    else done();
  } catch(err) {
    micBtn.classList.remove('thinking');
    setStatus('Transcription failed');
    console.error('[MIA] Whisper error:', err);
    done();
  }
}

// ── Commands ──────────────────────────────────────────────────────────────────

const VID = 'VH-001';
let miaTemp = 22;

const COMMANDS = [
  // Doors
  { phrases: ['front left'],  reply: 'Opening front left door.',   action: () => carDoor('front-left') },
  { phrases: ['front right'], reply: 'Opening front right door.',  action: () => carDoor('front-right') },
  { phrases: ['back left', 'rear left'],   reply: 'Opening back left door.',   action: () => carDoor('back-left') },
  { phrases: ['back right', 'rear right'], reply: 'Opening back right door.',  action: () => carDoor('back-right') },
  { phrases: ['boot', 'trunk'],            reply: 'Opening the boot.',          action: () => carDoor('boot') },
  { phrases: ['engine', 'hood', 'frunk'],  reply: 'Opening the engine hood.',   action: () => carDoor('engine') },
  { phrases: ['close doors', 'close all', 'reset doors', 'all doors'], reply: 'Closing all doors.', action: () => carDoor('normal') },
  // Locks
  { phrases: ['unlock the car', 'unlock car', 'unlock doors', 'unlock vehicle'], reply: 'Unlocking the car.',  action: () => lockCar(false) },
  { phrases: ['lock the car',   'lock car',   'lock doors',   'lock vehicle'],   reply: 'Locking the car.',    action: () => lockCar(true) },
  // Climate — AC must come before temp so "ac on/off" matches first
  { phrases: ['ac on', 'turn on ac', 'start ac', 'air conditioning on'],  reply: 'Turning on the AC.',  action: () => setAC(true) },
  { phrases: ['ac off', 'turn off ac', 'stop ac', 'air conditioning off'], reply: 'Turning off the AC.', action: () => setAC(false) },
  { phrases: ['temperature up', 'temp up', 'warmer', 'hotter', 'increase temp', 'raise temp'],
    reply: () => `Increasing temperature to ${miaTemp} degrees.`, action: () => changeTemp(1) },
  { phrases: ['temperature down', 'temp down', 'cooler', 'colder', 'decrease temp', 'lower temp'],
    reply: () => `Decreasing temperature to ${miaTemp} degrees.`, action: () => changeTemp(-1) },
];

function matchCommand(text) {
  const s = text.toLowerCase().replace(/[^a-z ]/g, ' ').replace(/\s+/g, ' ').trim();
  const wordCount = s.split(' ').filter(Boolean).length;
  // Hallucinations are long sentences; commands are ≤8 words
  if (wordCount > 8) return null;
  const words = s.split(' ');
  for (const cmd of COMMANDS) {
    for (const phrase of cmd.phrases) {
      // Every word in the phrase must appear as a whole word in the transcript
      if (phrase.split(' ').every(w => words.includes(w))) return cmd;
    }
  }
  return null;
}

async function handleCommand(userText) {
  micBtn.classList.remove('thinking');
  showTranscript(userText);
  const cmd = matchCommand(userText);
  if (cmd) {
    await cmd.action();
    const reply = typeof cmd.reply === 'function' ? cmd.reply() : cmd.reply;
    speak(reply);
  } else {
    speak("Sorry, I didn't catch that. Try saying: lock the car, AC on, or open front left door.");
  }
}

async function carDoor(door) {
  await fetch('/demo/car-door/' + door, { method: 'POST' });
}

async function lockCar(locked) {
  await fetch('/api/vehicles/' + VID + '/commands', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ type: 'lock.set', payload: { locked } }),
  });
}

async function setAC(on) {
  await fetch('/api/vehicles/' + VID + '/climate', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ on }),
  });
}

async function changeTemp(delta) {
  miaTemp = Math.min(30, Math.max(16, miaTemp + delta));
  await fetch('/api/vehicles/' + VID + '/climate', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ target_temp_c: miaTemp }),
  });
}

function toggleCmdPanel() {
  document.getElementById('cmd-panel').classList.toggle('open');
}

connect();
</script>
</body>
</html>"""

@router.get("/live")
def avatar_live():
    key    = os.environ.get("SPEECH_KEY", "")
    region = os.environ.get("SPEECH_REGION", "eastus")
    html   = _LIVE_HTML.replace("INJECT_KEY", key).replace("INJECT_REGION", region)
    return Response(content=html, media_type="text/html", headers={
        "Cache-Control": "no-store, no-cache, must-revalidate",
        "Pragma": "no-cache",
    })


@router.get("/status")
def avatar_status():
    return {
        "live_url": "/avatar/live",
        "speech_region": SPEECH_REGION,
        "ready": bool(SPEECH_KEY and SPEECH_REGION),
    }
