from fastapi import APIRouter, HTTPException
from fastapi.responses import HTMLResponse

from blockchain import NODES, get_chain, get_recent_blocks, status, verify_all, verify_chain
from packages import PACKAGES
from pqcrypto_layer import PQ_ALGORITHM

router = APIRouter(prefix="/blockchain")


@router.get("/status")
def blockchain_status():
    return status()


@router.get("/verify")
def blockchain_verify():
    return verify_all()


@router.get("/verify/{node_id}")
def blockchain_verify_node(node_id: str):
    if node_id not in NODES:
        raise HTTPException(status_code=404, detail="Unknown node")
    return verify_chain(node_id)


@router.get("/chain/{node_id}")
def blockchain_chain(node_id: str, limit: int = 200):
    if node_id not in NODES:
        raise HTTPException(status_code=404, detail="Unknown node")
    chain = get_chain(node_id)
    if limit > 0:
        chain = chain[-limit:]
    return {"node_id": node_id, "blocks": chain}


@router.get("/recent")
def blockchain_recent(limit: int = 25):
    return {"blocks": get_recent_blocks(limit)}


@router.get("/explorer", response_class=HTMLResponse)
def blockchain_explorer():
    pkg = PACKAGES.get("pkg-v2-legit", {})
    ed25519_sig  = pkg.get("signature_ed25519", "—")
    pq_sig       = pkg.get("pq_signature", "—")
    pq_pub       = pkg.get("pq_public_key", "—")
    sha256_hash  = pkg.get("file_hash_sha256", "—")
    chain_status = status()

    return f"""<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<title>TRUSTCHAIN X — Blockchain Explorer</title>
<style>
@import url('https://fonts.googleapis.com/css2?family=Share+Tech+Mono&family=Orbitron:wght@700;900&display=swap');
:root {{ --green:#00ff41; --red:#ff0040; --blue:#00d4ff; --orange:#ff8c00; }}
* {{ margin:0; padding:0; box-sizing:border-box; }}
body {{
  background:#030a06;
  background-image: linear-gradient(rgba(0,255,65,.03) 1px,transparent 1px),linear-gradient(90deg,rgba(0,255,65,.03) 1px,transparent 1px);
  background-size:44px 44px;
  color:var(--green); font-family:'Share Tech Mono',monospace;
  min-height:100vh; padding:24px;
}}
body::after {{
  content:''; position:fixed; inset:0;
  background:repeating-linear-gradient(0deg,transparent,transparent 3px,rgba(0,0,0,.07) 3px,rgba(0,0,0,.07) 4px);
  pointer-events:none; z-index:9999;
}}
h1 {{ font-family:'Orbitron',monospace; font-size:14px; letter-spacing:5px; color:var(--green);
  text-shadow:0 0 20px rgba(0,255,65,.5); margin-bottom:24px; }}
a {{ color:rgba(0,255,65,.5); font-size:10px; letter-spacing:2px; text-decoration:none; }}
a:hover {{ color:var(--green); }}

/* node grid */
.nodes {{ display:grid; grid-template-columns:repeat(3,1fr); gap:12px; margin-bottom:24px; }}
.node-card {{
  border:1px solid rgba(0,255,65,.2); border-top:2px solid var(--green);
  padding:14px 16px; background:rgba(0,255,65,.02);
}}
.node-name {{ font-family:'Orbitron',monospace; font-size:10px; letter-spacing:3px; color:var(--green); margin-bottom:8px; }}
.node-row {{ display:flex; justify-content:space-between; font-size:10px; margin-top:4px; }}
.node-lbl {{ color:rgba(0,255,65,.4); letter-spacing:1px; }}
.node-val {{ color:#e0e0e0; word-break:break-all; max-width:180px; text-align:right; }}
.consensus {{ font-family:'Orbitron',monospace; font-size:9px; letter-spacing:3px;
  color:var(--green); text-align:center; padding:10px;
  border:1px solid rgba(0,255,65,.3); background:rgba(0,255,65,.04); margin-bottom:24px; }}

/* crypto panel */
.crypto-panel {{
  border:1px solid rgba(0,212,255,.2); border-top:2px solid var(--blue);
  padding:16px; background:rgba(0,212,255,.02); margin-bottom:24px;
}}
.crypto-title {{ font-family:'Orbitron',monospace; font-size:10px; letter-spacing:3px;
  color:var(--blue); margin-bottom:14px; }}
.sig-row {{ margin-bottom:12px; }}
.sig-lbl {{ font-size:9px; letter-spacing:2px; color:rgba(0,212,255,.5); margin-bottom:4px; }}
.sig-val {{
  font-size:10px; color:rgba(0,212,255,.85);
  background:rgba(0,212,255,.04); border:1px solid rgba(0,212,255,.15);
  padding:8px 12px; word-break:break-all; line-height:1.7;
}}
.hash-val {{
  font-size:10px; color:rgba(0,255,65,.85);
  background:rgba(0,255,65,.04); border:1px solid rgba(0,255,65,.15);
  padding:8px 12px; word-break:break-all; line-height:1.7;
}}

/* block feed */
.section-title {{ font-family:'Orbitron',monospace; font-size:9px; letter-spacing:4px;
  color:rgba(0,255,65,.4); margin-bottom:12px; }}
#block-feed {{ display:flex; flex-direction:column; gap:8px; }}
.block {{
  border:1px solid rgba(0,255,65,.15); border-left:3px solid var(--green);
  padding:12px 16px; background:rgba(0,255,65,.02);
  display:grid; grid-template-columns:60px 1fr; gap:12px;
}}
.block.blocked {{ border-left-color:var(--red); background:rgba(255,0,64,.03); }}
.block.genesis {{ border-left-color:rgba(0,212,255,.6); background:rgba(0,212,255,.02); }}
.block-idx {{
  font-family:'Orbitron',monospace; font-size:20px; font-weight:900;
  color:rgba(0,255,65,.3); line-height:1; padding-top:2px;
}}
.block.blocked .block-idx {{ color:rgba(255,0,64,.3); }}
.block-body {{ display:flex; flex-direction:column; gap:5px; }}
.block-event {{ font-size:12px; color:#e0e0e0; }}
.block-badge {{
  display:inline-block; font-size:9px; letter-spacing:1.5px; padding:2px 8px;
  border-radius:1px; margin-right:8px;
}}
.badge-pass     {{ background:rgba(0,255,65,.15);  color:var(--green); border:1px solid rgba(0,255,65,.3); }}
.badge-blocked  {{ background:rgba(255,0,64,.15);  color:var(--red);   border:1px solid rgba(255,0,64,.4); }}
.badge-genesis  {{ background:rgba(0,212,255,.15); color:var(--blue);  border:1px solid rgba(0,212,255,.3); }}
.block-hash-row {{ display:flex; gap:6px; flex-wrap:wrap; margin-top:3px; }}
.hash-pill {{
  font-size:9px; color:rgba(0,255,65,.5); background:rgba(0,255,65,.05);
  border:1px solid rgba(0,255,65,.12); padding:3px 8px; letter-spacing:.5px;
}}
.hash-pill.prev {{ color:rgba(255,140,0,.6); background:rgba(255,140,0,.05); border-color:rgba(255,140,0,.15); }}
.block-meta {{ font-size:9px; color:rgba(0,255,65,.3); }}
@keyframes slideIn {{ from{{opacity:0;transform:translateX(-8px)}} to{{opacity:1;transform:translateX(0)}} }}
.block-new {{ animation:slideIn .4s ease; }}
</style>
</head>
<body>
<div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:24px;">
  <h1>&#9741; TRUSTCHAIN X — BLOCKCHAIN EXPLORER</h1>
  <a href="/dashboard">&#9664; BACK TO COMMAND CENTER</a>
</div>

<div class="nodes" id="nodes">
  {''.join(f'''<div class="node-card">
    <div class="node-name">&#11044; {n.upper()}</div>
    <div class="node-row"><span class="node-lbl">HEIGHT</span><span class="node-val" id="h-{n}">—</span></div>
    <div class="node-row"><span class="node-lbl">TIP HASH</span><span class="node-val" id="t-{n}" style="font-size:9px;">—</span></div>
    <div class="node-row"><span class="node-lbl">INTEGRITY</span><span class="node-val" id="v-{n}">—</span></div>
  </div>''' for n in ['node-alpha','node-beta','node-gamma'])}
</div>

<div class="consensus" id="consensus-bar">&#9679; CHECKING CONSENSUS...</div>

<!-- Crypto keys / signatures panel -->
<div class="crypto-panel">
  <div class="crypto-title">&#128273; FIRMWARE CRYPTOGRAPHIC PROOF — pkg-v2-legit (v2.0.0)</div>
  <div class="sig-row">
    <div class="sig-lbl">SHA-256 FILE HASH</div>
    <div class="hash-val">{sha256_hash}</div>
  </div>
  <div class="sig-row">
    <div class="sig-lbl">ED25519 SIGNATURE</div>
    <div class="sig-val">{ed25519_sig}</div>
  </div>
  <div class="sig-row">
    <div class="sig-lbl">POST-QUANTUM SIGNATURE &nbsp;·&nbsp; {PQ_ALGORITHM}</div>
    <div class="sig-val">{pq_sig}</div>
  </div>
  <div class="sig-row">
    <div class="sig-lbl">PQ PUBLIC KEY</div>
    <div class="sig-val">{pq_pub}</div>
  </div>
</div>

<div class="section-title">&#9654; IMMUTABLE EVENT LEDGER (LIVE)</div>
<div id="block-feed"><div style="color:rgba(0,255,65,.2);letter-spacing:4px;font-size:12px;">LOADING...</div></div>

<script>
let lastHeight = -1;

async function loadNodes() {{
  try {{
    const [s, v] = await Promise.all([
      fetch('/blockchain/status').then(r=>r.json()),
      fetch('/blockchain/verify').then(r=>r.json()),
    ]);
    const nodes = ['node-alpha','node-beta','node-gamma'];
    nodes.forEach(n => {{
      const hEl = document.getElementById('h-'+n);
      const tEl = document.getElementById('t-'+n);
      const vEl = document.getElementById('v-'+n);
      if (hEl) hEl.textContent = s.heights?.[n] ?? '—';
      if (tEl) tEl.textContent = (s.tips?.[n] || '—').slice(0,20) + '...' + (s.tips?.[n] || '').slice(-8);
      const vr = v.nodes?.find(x=>x.node_id===n);
      if (vEl) {{
        vEl.textContent = vr?.valid ? '✓ VALID' : '✗ TAMPERED';
        vEl.style.color = vr?.valid ? 'var(--green)' : 'var(--red)';
      }}
    }});
    const cb = document.getElementById('consensus-bar');
    if (s.consensus) {{
      cb.textContent = '⬤ CONSENSUS ACHIEVED — ALL 3 NODES IN SYNC — HEIGHT ' + s.network_height;
      cb.style.color = 'var(--green)';
      cb.style.borderColor = 'rgba(0,255,65,.3)';
    }} else {{
      cb.textContent = '⚠ CONSENSUS LOST — NODES OUT OF SYNC';
      cb.style.color = 'var(--red)';
      cb.style.borderColor = 'rgba(255,0,64,.4)';
    }}
    if (s.network_height !== lastHeight) {{
      lastHeight = s.network_height;
      loadBlocks();
    }}
  }} catch(e) {{ console.error(e); }}
}}

async function loadBlocks() {{
  try {{
    const d = await fetch('/blockchain/recent?limit=40').then(r=>r.json());
    const blocks = d.blocks || [];
    const feed = document.getElementById('block-feed');
    if (!blocks.length) {{ feed.innerHTML = '<div style="color:rgba(0,255,65,.2);letter-spacing:4px;font-size:12px;">NO BLOCKS YET — LAUNCH AN ATTACK TO BEGIN</div>'; return; }}
    feed.innerHTML = blocks.map((b, i) => {{
      const ev = b.event || {{}};
      const isGenesis = ev.type === 'GENESIS';
      const isBlocked = ev.result === 'BLOCKED' || ev.result === 'INTERCEPTED';
      const cls = isGenesis ? 'genesis' : isBlocked ? 'blocked' : '';
      const newCls = i === 0 ? ' block-new' : '';
      const badgeCls = isGenesis ? 'badge-genesis' : isBlocked ? 'badge-blocked' : 'badge-pass';
      const badgeTxt = isGenesis ? 'GENESIS' : (ev.result || 'UNKNOWN');
      const scenario = ev.scenario ? ` · ${{ev.scenario}}` : '';
      const reason   = ev.reason   ? `<div style="font-size:10px;color:rgba(255,255,255,.4);margin-top:2px;">${{ev.reason}}</div>` : '';
      const ts = b.timestamp ? new Date(b.timestamp).toLocaleTimeString('en-GB',{{hour12:false}}) : '';
      return `<div class="block ${{cls}}${{newCls}}">
        <div class="block-idx">#${{b.index}}</div>
        <div class="block-body">
          <div class="block-event">
            <span class="block-badge ${{badgeCls}}">${{badgeTxt}}</span>
            ${{isGenesis ? 'Ledger initialized' : (ev.scenario || ev.message || ev.type || '—')}}${{scenario !== (' · ' + (ev.scenario||'')) ? '' : ''}}
          </div>
          ${{reason}}
          <div class="block-hash-row">
            <span class="hash-pill">&#9670; HASH: ${{(b.hash||'').slice(0,16)}}...${{(b.hash||'').slice(-8)}}</span>
            <span class="hash-pill prev">&#9668; PREV: ${{(b.prev_hash||'').slice(0,16)}}...${{(b.prev_hash||'').slice(-8)}}</span>
          </div>
          <div class="block-meta">${{ts}} &nbsp;·&nbsp; device: ${{ev.device_id||'—'}} &nbsp;·&nbsp; pkg: ${{ev.package_id||'—'}}</div>
        </div>
      </div>`;
    }}).join('');
  }} catch(e) {{ console.error(e); }}
}}

loadNodes();
setInterval(loadNodes, 2000);
</script>
</body>
</html>"""
