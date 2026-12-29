"use strict";
const $ = id => document.getElementById(id);
const esc = v => String(v ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const TZ = "America/New_York";
const timeFmt = new Intl.DateTimeFormat("en-US", {timeZone:TZ,hour:"numeric",minute:"2-digit",timeZoneName:"short"});
const dateFmt = new Intl.DateTimeFormat("en-US", {timeZone:TZ,weekday:"short",month:"short",day:"numeric",year:"numeric"});
const stampFmt = new Intl.DateTimeFormat("en-US", {timeZone:TZ,month:"short",day:"numeric",hour:"numeric",minute:"2-digit",timeZoneName:"short"});
const hmFmt = new Intl.DateTimeFormat("en-US", {timeZone:TZ,hour:"numeric",minute:"2-digit",timeZoneName:"short"});
const t = s => s ? stampFmt.format(new Date(s*1000)) : "—";
const hm = s => s ? hmFmt.format(new Date(s*1000)) : "—";
function mib(n){ return n==null ? "—" : Math.round(n/1048576).toLocaleString("en-US"); }
function gib(n){ const v=n/1073741824; return (v>=10? v.toFixed(0) : v.toFixed(1)); }
function size(n){ if(n==null) return "—"; return n>=1073741824 ? gib(n)+" GiB" : Math.round(n/1048576)+" MiB"; }
function pct(n){ return (Math.round((Number(n)||0)*10)/10).toFixed(1)+"%"; }
function duration(s){ s=Math.floor(s||0); const d=Math.floor(s/86400),h=Math.floor(s%86400/3600),m=Math.floor(s%3600/60); if(d) return d+"d "+h+"h "+m+"m"; if(h) return h+"h "+m+"m"; return m+"m "+(s%60)+"s"; }
function set(id,html){const el=$(id);if(el && el.innerHTML!==html)el.innerHTML=html;}
const activityHTML={};
let highlightTarget="", highlightUntil=0, pendingHash=location.hash.slice(1);
function setActivity(id,html){
  const el=$(id);
  if(!el || activityHTML[id]===html) return;
  const scrolls=[];
  if(el._saved){ scrolls.push([null,el.scrollTop,el.scrollLeft]); }
  el.querySelectorAll("[data-scroll]").forEach((n,i)=>scrolls.push([n.getAttribute("data-scroll"),n.scrollTop,n.scrollLeft]));
  el.innerHTML=html;
  activityHTML[id]=html;
  for(const [key,top,left] of scrolls){
    const n=key?el.querySelector('[data-scroll="'+key+'"]'):el;
    if(n){n.scrollTop=top;n.scrollLeft=left;}
  }
  applyHighlight();
}
function applyHighlight(){
  document.querySelectorAll(".activity-highlight").forEach(e=>e.classList.remove("activity-highlight"));
  if(!highlightTarget || Date.now()>highlightUntil) return;
  const el=$(highlightTarget);
  if(el) el.classList.add("activity-highlight");
}
function revealActivity(target,smooth=true){
  if(!target) return false;
  const el=$(target);
  if(!el) return false;
  for(let n=el;n;n=n.parentElement){ if(n.tagName==="DETAILS") n.open=true; }
  highlightTarget=target; highlightUntil=Date.now()+3500;
  applyHighlight();
  const reduced=window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  el.scrollIntoView({behavior:smooth&&!reduced?"smooth":"auto",block:"center",inline:"nearest"});
  setTimeout(()=>{if(highlightTarget===target && Date.now()>=highlightUntil){highlightTarget="";applyHighlight();}},3600);
  return true;
}
document.addEventListener("click",e=>{
  const a=e.target.closest("#actflags a[data-target]");
  if(!a || e.button!==0 || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
  e.preventDefault();
  const target=a.getAttribute("data-target");
  if(!revealActivity(target)){
    const status=$("actflagstatus");
    if(status) status.textContent="This activity is no longer displayed. It may have ended or refreshed.";
  } else {
    const status=$("actflagstatus"); if(status) status.textContent="";
  }
});
window.addEventListener("hashchange",()=>{pendingHash=location.hash.slice(1); if(revealActivity(pendingHash,false)) pendingHash="";});

const fullET=new Intl.DateTimeFormat("en-US",{timeZone:TZ,month:"short",day:"numeric",year:"numeric",hour:"numeric",minute:"2-digit",second:"2-digit",timeZoneName:"short"});
const et=s=>s?fullET.format(new Date(s*1000)):"—";
function authLabel(a){
  if(!a || !a.method) return '<span class="muted">Authentication method not recorded since boot</span>';
  if(a.method==="password" || a.method.startsWith("keyboard-interactive")) return pill(a.method,"red");
  if(a.method==="publickey") return pill("publickey","green")+' <span class="mono">'+esc((a.key_type? a.key_type+" ":"")+(a.fingerprint||"fingerprint unavailable"))+'</span>';
  return esc(a.method);
}
function securityTags(e){
  return (e.security||[]).length?' <span class="security-tags" title="Security-relevant events are always retained since boot">'+pill("retained · "+e.security.join(", "),e.security.some(x=>x!=="public IP")?"red":"")+'</span>':'';
}
function priorityEvent(e){
  return (e.security||[]).some(x=>x!=="public IP");
}
function txt(id,v){const el=$(id); if(el && el.textContent!==String(v)) el.textContent=v;}
function pill(text,cls){return '<span class="pill-s '+(cls||"")+'">'+esc(text)+'</span>';}
function kv(k,v,cls){return '<div class="kv"><span class="k">'+esc(k)+'</span><span class="v '+(cls||"")+'">'+v+'</span></div>';}
function sys(d,key){ const s=(d.system||{})[key]; return s ? s.data : null; }
function det(d){ const s=(d.system||{}).details; return s && s.data ? s.data : {}; }
function isTs(ip){ return /^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(ip||"") || /^fd7a:115c:a1e0:/i.test(ip||""); }
function yn(v, yes="yes", no="no"){ return v===yes; }
function cap(s){ s=String(s||""); return s.charAt(0).toUpperCase()+s.slice(1); }
function rebootTimeET(hhmm){
  // Unattended-Upgrade::Automatic-Reboot-Time is in the server's local time (UTC here).
  const m=/^(\d{1,2}):(\d\d)$/.exec(hhmm||""); if(!m) return "";
  const d=new Date(); d.setUTCHours(+m[1], +m[2], 0, 0);
  return hmFmt.format(d);
}

function header(d, D){
  const p = D.platform || {};
  const info = d.info || {};
  const prov = [p.virt_label, [p.provider, p.location].filter(Boolean).join(", ")].filter(Boolean).join(" · ");
  if(info.hostname) txt("fqdn", info.hostname);
  txt("info", [info.os, "Kernel "+info.kernel, prov].filter(Boolean).join(" · "));
  const nets = d.network || [];
  const addr = name => (nets.find(n=>n.name===name)||{}).addresses || [];
  const pub = nets.filter(n=>n.default).flatMap(n=>n.addresses||[]);
  const v4 = pub.find(a=>!a.includes(":")) || addr("enp1s0").find(a=>!a.includes(":")) || "—";
  const v6 = pub.find(a=>a.includes(":")) || "—";
  const ts = addr("tailscale0").find(a=>!a.includes(":")) || ((sys(d,"tailscale")||{}).self||{}).ip || "—";
  const ntp = p.ntp_synchronized ? "NTP synced" : (p.ntp_enabled ? "NTP not synced" : "NTP off");
  set("ipbar",
    '<span><b class="cyan">IPV4</b><span class="v">'+esc(v4)+'</span></span>'+
    '<span><b class="violet">IPV6</b><span class="v">'+esc(v6)+'</span></span>'+
    '<span><b class="green">TAILSCALE</b><span class="v">'+esc(ts)+'</span></span>'+
    '<span><b class="blue">UPTIME</b><span>'+esc(duration(d.uptime))+'</span></span>'+
    '<span><b class="muted">BOOTED</b><span>'+esc(p.boot_time ? t(p.boot_time) : "—")+'</span></span>'+
    '<span><b class="'+(p.ntp_synchronized?"green":"amber")+'">UTC · '+esc(ntp.toUpperCase())+'</b></span>');
}

function cards(d, D){
  const p = D.platform || {};
  const c = d.cpu || {percent:0};
  txt("cpu", pct(c.percent)); $("cpubar").style.width = Math.min(100,c.percent)+"%";
  txt("cpudetail", (info_cores(d))+" vCPU · "+((D.platform||{}).cpu_model || d.info.cpu_model || ""));
  txt("cpuload", "Load "+(d.load||[]).map(x=>Number(x).toFixed(2)).join(" / "));
  const m = d.memory;
  txt("mem", pct(m.percent)); $("membar").style.width = Math.min(100,m.percent)+"%";
  txt("memdetail", mib(m.used)+" / "+mib(m.total)+" MiB used");
  txt("memavail", mib(m.available)+" MiB available");
  txt("swap", m.swap_total ? pct(m.swap_percent) : "none"); $("swapbar").style.width = Math.min(100,m.swap_percent||0)+"%";
  txt("swapdetail", m.swap_total ? mib(m.swap_used)+" / "+mib(m.swap_total)+" MiB used" : "No swap configured");
  const sw = (p.swaps||[])[0];
  txt("swapinfo", (sw ? (sw.type==="file"?"Single swapfile":sw.name) : "") + (p.swappiness!=null ? " · swappiness "+p.swappiness : ""));
  const r = (d.disks||[]).find(x=>x.mount==="/") || (d.disks||[])[0];
  if(r){
    txt("disk", Math.round(r.percent)+"%"); $("diskbar").style.width = Math.min(100,r.percent)+"%";
    txt("diskdetail", gib(r.used)+" / "+gib(r.total)+" GiB used");
    txt("diskavail", gib(r.available)+" GiB available · "+r.fs);
  }
}
function info_cores(d){ return (d.info||{}).cores || (d.cpu.cores||[]).length; }

function sshPanel(d, D){
  const s = D.ssh;
  if(!s){ set("ssh", '<div class="empty">Waiting for details…</div>'); return; }
  const rootOff = s.permit_root_login === "no";
  const pwOff = s.password_authentication === "no";
  const matches = s.matches || [];
  const pwExceptions = matches.filter(m => m.effective_password === "yes");
  const hardened = rootOff && pwOff && s.pubkey_authentication === "yes";
  set("sshb", hardened ? pill(pwExceptions.length ? "HARDENED · "+pwExceptions.length+" EXCEPTION"+(pwExceptions.length===1?"":"S") : "HARDENED", pwExceptions.length ? "amber" : "green") : pill("REVIEW", "amber"));
  let h = "";
  h += kv("SSH port", esc((s.ports||["22"]).join(", "))+" · IPv4 + IPv6");
  h += kv("Root login", rootOff ? "Disabled" : esc(s.permit_root_login), rootOff ? "green" : "red");
  h += kv("Default authentication", pwOff ? (s.pubkey_authentication==="yes" ? "Public key only" : "Password off") : "Password allowed", pwOff ? "green" : "amber");
  h += kv("Allowed users", esc((s.allow_users||[]).join(", ") || "any"));
  const notes = [];
  for(const m of matches){
    const ts = /100\.64\.0\.0\/10/.test(m.criteria);
    if(m.effective_password === "yes") notes.push("Exception: <b>"+esc(m.user)+"</b> can use a password "+(ts && !/!100\.64/.test(m.criteria) ? "over Tailscale ("+esc(m.criteria.replace(/^User \S+ Address /,""))+")" : "when matching <span class=\"mono\">"+esc(m.criteria)+"</span>")+".");
    else if(/denyusers/i.test(Object.keys(m.settings||{}).join(","))) {
      const denied = !(m.effective_allowusers||"").split(" ").includes(m.user) || (m.effective_denyusers||"").split(" ").includes(m.user);
      notes.push("<span class=\"mono\">Match "+esc(m.criteria)+"</span> sets DenyUsers "+esc(m.settings.denyusers)+(denied ? "." : ", but it is not enforced in practice."));
    }
  }
  const pk = s.public_key_logins || {};
  const restricted = matches.filter(m => /!/.test(m.criteria)).map(m=>m.user);
  for(const u of new Set(restricted)){
    if(pk[u]) notes.push("<b>"+esc(u)+"</b> logged in with a key from outside Tailscale "+pk[u]+" time"+(pk[u]===1?"":"s")+" since boot, so a Tailscale-only restriction is not enforced for key logins.");
  }
  if(notes.length) h += '<div class="note">'+notes.join("<br>")+'</div>';
  const dormant = (s.overrides||[]).filter(o=>o.dormant);
  if(dormant.length) h += '<div class="foot-note">Dormant overrides (shadowed by earlier settings): '+dormant.map(o=>'<span class="mono">'+esc(o.file)+'</span> '+esc(o.key)+' '+esc(o.value)).join("; ")+'.</div>';
  const src = (s.failed_password_sources||[]).map(x=>esc(x.ip)+(x.tailscale?" (Tailscale)":"")).join(", ");
  h += '<div class="foot-note" style="margin-top:10px;color:#cbd5e1">'+s.failed_passwords+' failed password'+(s.failed_passwords===1?"":"s")+(src?" from "+src:"")+' since boot<br>'+
       s.rejected_disallowed+' rejected disallowed login'+(s.rejected_disallowed===1?"":"s")+' · '+s.empty_user_probes+' empty-user probe'+(s.empty_user_probes===1?"":"s")+'</div>';
  set("ssh", h);
}

function scopeLabel(p){
  const a = p.address || "";
  if(p.scope==="local") return "Loopback only";
  if(p.scope==="tailscale") return a.includes(":") ? "Tailscale IPv6" : "Tailscale IPv4";
  if(a==="0.0.0.0" || a==="*" ) return "All interfaces (IPv4)";
  if(a==="::") return "All interfaces";
  return a;
}
function fwPanel(d, D){
  const f = D.firewall || {};
  set("fwb", f.active ? pill("UFW ACTIVE","green") : pill("UFW INACTIVE","red"));
  const ports = sys(d,"ports") || [];
  const seen = new Set(); const rows = [];
  for(const p of ports){
    const key = p.port+"/"+p.proto+"/"+p.process+"/"+scopeLabel(p);
    if(seen.has(key)) continue; seen.add(key);
    rows.push('<tr><td class="mono">'+esc(p.port)+"/"+esc(String(p.proto).toLowerCase())+'</td><td>'+esc(p.process)+'</td><td class="muted">'+esc(scopeLabel(p))+'</td></tr>');
  }
  let h = rows.length ? '<div class="tablewrap"><table><thead><tr><th>Port</th><th>Process</th><th>Binding</th></tr></thead><tbody>'+rows.join("")+'</tbody></table></div>' : '<div class="empty">No listening ports reported</div>';
  const df = f.defaults || {};
  h += '<div class="foot-note" style="color:#cbd5e1">Default '+esc(df.input||"?")+' incoming · '+esc(df.forward||"?")+' forwarded · IPv4 and IPv6</div>';
  const fb = D.fail2ban || {};
  const live = sys(d,"fail2ban") || [];
  const banned = live.reduce((a,j)=>a+(j.current_banned||0),0);
  const js = (fb.jails||[]).map(j=>esc(j.jail)+", "+j.maxretry+" tries / "+Math.round((j.findtime||0)/60)+" min → "+(j.bantime>=3600 ? (j.bantime/3600)+"h" : Math.round((j.bantime||0)/60)+" min")+" ban");
  h += '<div class="foot-note">Fail2ban '+(fb.active ? "active" : "inactive")+(js.length ? ": "+js.join("; ") : "")+" · "+banned+" banned now.</div>";
  if(f.active && !f.log_file) h += '<div class="note">Firewall log file /var/log/ufw.log is missing'+(f.log_error ? " (rsyslog: permission denied)" : "")+'. '+esc(f.blocked_since_boot)+' blocked packets are still recorded in the kernel journal.</div>';
  set("fw", h);
}

function svcPanel(d, D){
  const s = D.services;
  if(!s){ set("svc", '<div class="empty">Waiting for details…</div>'); return; }
  const failed = s.failed || [];
  set("svcb", failed.length ? pill(failed.length+" FAILED","red") : pill("ALL OK","green"));
  const ts = sys(d,"tailscale") || {};
  let h = '<div class="row" style="align-items:flex-end;margin-bottom:8px"><div><span class="big green">'+s.running+'</span> <span class="muted">services running</span></div>'+(s.system_state && s.system_state!=="running" ? pill("systemd "+s.system_state,"amber") : pill("systemd running","green"))+'</div>';
  h += '<div class="cols2">';
  const left = [], right = [];
  const ver = n => { const x=(D.tooling||[]).find(t=>t.name===n); return x && x.installed ? " "+x.version : ""; };
  left.push('<div class="svc"><i class="dot green"></i>Docker'+esc(ver("Docker"))+'</div>');
  left.push('<div class="svc"><i class="dot '+(ts.state==="Running"?"green":"amber")+'"></i>Tailscale'+esc(ver("Tailscale"))+'</div>');
  const w = Object.fromEntries((s.watched||[]).map(x=>[x.unit,x]));
  const ok = u => w[u] && w[u].active==="active";
  left.push('<div class="svc"><i class="dot '+(ok("ssh")&&ok("cron")&&ok("fail2ban")?"green":"red")+'"></i>SSH · cron · fail2ban</div>');
  for(const f of failed) left.push('<div class="svc"><i class="dot red"></i>'+esc(f.unit.replace(/\.service$/,""))+'</div>');
  right.push('<div class="svc"><span class="st '+(s.containers?"green":"muted")+'" style="margin-left:0">'+(s.containers ?? "—")+' container'+(s.containers===1?"":"s")+' · '+(s.images ?? "—")+' image'+(s.images===1?"":"s")+'</span></div>');
  right.push('<div class="svc"><span class="st '+(ts.state==="Running"?"green":"amber")+'" style="margin-left:0">'+esc(ts.state==="Running" ? "Connected" : (ts.state||"unknown"))+'</span></div>');
  right.push('<div class="svc"><span class="st '+([ok("ssh"),ok("cron"),ok("fail2ban")].every(Boolean)?"green":"red")+'" style="margin-left:0">'+([ok("ssh"),ok("cron"),ok("fail2ban")].every(Boolean)?"Running":"Check")+'</span></div>');
  for(const f of failed) right.push('<div class="svc"><span class="st red" style="margin-left:0">'+esc(/does not match/.test(f.reason) ? "Version mismatch" : "Failed")+'</span></div>');
  h += '<div>'+left.join("")+'</div><div>'+right.join("")+'</div></div>';
  const reasons = [...new Set(failed.map(f=>f.reason).filter(Boolean))];
  if(reasons.length) h += '<div class="foot-note">'+reasons.map(r=>esc(r.replace(/^Failed to load daemon: failed to load engine: /,""))).join("<br>")+'</div>';
  const apps = s.apps || [];
  h += '<div class="foot-note">'+(apps.length ? apps.map(a=>esc(a.unit)+": "+esc(a.active)).join(" · ") : "No Spotify or Discord bot service is running yet.")+'</div>';
  set("svc", h);
}

function usersPanel(d, D){
  const users = D.users || [];
  let h = users.length ? '<table><thead><tr><th>User</th><th>Privileges</th><th class="num">SSH keys</th></tr></thead><tbody>'+users.map(u=>
    '<tr><td><b>'+esc(u.user)+'</b></td><td class="muted">'+esc((u.privileges||[]).join(" + ") || "Standard user")+'</td><td class="num">'+esc(u.keys)+'</td></tr>').join("")+'</tbody></table>' : '<div class="empty">Waiting for details…</div>';
  const sessions = D.sessions || [];
  const roots = sessions.filter(s=>s.user==="root");
  const lock = ((D.provisioning||{}).timeline||[]).find(e=>/Root SSH locked/.test(e.label));
  if(roots.length){
    const first = roots.slice().sort((a,b)=>(a.started||0)-(b.started||0))[0];
    const pre = lock && first.started && first.started < lock.time;
    h += '<div class="note'+(pre?" bad":"")+'">'+roots.length+' root session'+(roots.length===1?"":"s")+' open'+(first.started?" · oldest from "+esc(hm(first.started)):"")+(pre?" (opened before the root SSH lockdown)":"")+(roots.some(r=>r.service==="tmux")?" · includes tmux":"")+'.</div>';
  } else {
    h += '<div class="foot-note">No open root sessions. '+sessions.length+' login session'+(sessions.length===1?"":"s")+' currently open.</div>';
  }
  const colors = ["var(--cyan)","var(--green)","var(--blue)","var(--violet)","var(--amber)"];
  h += '<div style="margin-top:12px">'+(d.disks||[]).map((m,i)=>{
    const c = m.percent>=95?"var(--red)":m.percent>=85?"var(--amber)":colors[i%colors.length];
    return '<div class="mrow"><span class="mono">'+esc(m.mount)+'</span><div class="bar"><i style="width:'+Math.max(1,Math.min(100,m.percent))+'%;--accent:'+c+'"></i></div><span class="u">'+size(m.used)+' / '+size(m.total)+' · '+Math.round(m.percent)+'%</span></div>';
  }).join("")+'</div>';
  set("users", h);
}

function updPanel(d, D){
  const u = sys(d,"updates") || {};
  const x = D.updates || {};
  const pkgs = u.packages || [];
  const sec = u.security || 0;
  const kern = pkgs.filter(p=>/^linux-(image|headers|virtual|generic|libc|tools|modules)/.test(p.name)).length;
  const regular = Math.max(0, (u.count||0) - sec);
  set("updb", u.reboot_required ? pill("REBOOT REQUIRED","amber") : (u.count ? pill(u.count+" PENDING","amber") : pill("UP TO DATE","green")));
  let h = '<div class="three-nums"><div><strong class="cyan">'+esc(u.count ?? "—")+'</strong><span>package upgrades</span></div><div><strong class="'+(kern?"amber":"muted")+'">'+kern+'</strong><span>kernel '+(x.kernel_security?"security":"updates")+'</span></div><div><strong class="'+(regular-kern>0?"violet":"muted")+'">'+Math.max(0, regular-kern)+'</strong><span>regular</span></div></div>';
  if(sec) h += '<div class="note bad">'+sec+' pending security update'+(sec===1?"":"s")+'.</div>';
  const fu = x.full_upgrade;
  if(fu) h += '<div class="foot-note" style="margin-top:0">Full upgrade also installs '+fu.new+' new package'+(fu.new===1?"":"s")+(fu.held ? " · "+fu.held+" held back" : "")+'.</div>';
  if(x.new_kernel) h += '<div class="foot-note">New kernel available: '+esc(x.new_kernel)+' (running '+esc(x.running_kernel)+(x.new_kernel_installed ? ", installed, reboot to use" : "")+').</div>';
  else h += '<div class="foot-note">Running kernel '+esc(x.running_kernel||d.info.kernel)+' is current.</div>';
  if((u.held||[]).length) h += '<div class="foot-note">Held: '+esc(u.held.join(", "))+'</div>';
  const ar = x.auto_reboot ? " · auto-reboot when needed at "+esc(rebootTimeET(x.auto_reboot_time)) : "";
  h += '<div class="note '+(x.auto_enabled?"ok":"bad")+'" style="margin-top:10px"><b>'+(x.auto_enabled ? "● Automatic security updates enabled" : "● Automatic updates disabled")+'</b><br>'+
       (x.auto_enabled ? "Auto-reboot "+(x.auto_reboot ? "when needed" : "off")+ar+"." : "Unattended upgrades are not enabled.")+'</div>';
  const j = D.journal || {};
  const srcs = (j.by_source||[]).map(s=>s.count+" "+s.source).join(", ");
  h += '<div class="foot-note">'+esc(j.errors_since_boot ?? "—")+' journal error'+((j.errors_since_boot===1)?"":"s")+' since boot'+(srcs?" ("+esc(srcs)+")":"")+(j.sudo_password_required ? ". "+j.sudo_password_required+" sudo attempt"+(j.sudo_password_required===1?"":"s")+" failed because a password was required." : ".")+'</div>';
  set("upd", h);
}

function toolsPanel(D){
  const list = D.tooling || [];
  if(!list.length){ set("tools", '<div class="empty">Waiting for details…</div>'); return; }
  const missing = list.filter(x=>!x.installed);
  set("toolb", missing.length ? pill(missing.length+" MISSING","amber") : pill("ALL PRESENT","green"));
  const half = Math.ceil(list.length/2);
  const col = arr => arr.map(x=>'<div class="tool"><span>'+esc(x.name)+'</span><span class="v'+(x.installed?"":" miss")+'">'+(x.installed?esc(x.version):"not installed")+'</span></div>').join("");
  let h = '<div class="cols2"><div>'+col(list.slice(0,half))+'</div><div>'+col(list.slice(half))+'</div></div>';
  if(missing.length) h += '<div class="foot-note">Not installed: '+esc(missing.map(x=>x.name).join(", "))+'. FFmpeg is needed for the SolSpotify audio pipeline.</div>';
  set("tools", h);
}

function provPanel(D){
  const p = D.provisioning;
  if(!p || !p.present){ set("prov", '<div class="empty">No VPSsetup records found</div>'); set("provb",""); return; }
  const done = (p.timeline||[]).some(e=>/Hardening run completed/.test(e.label));
  set("provb", done ? pill("COMPLETED","green") : pill("INCOMPLETE","amber"));
  let h = '<ul class="tl">'+(p.timeline||[]).map(e=>'<li><span class="t">'+esc(hm(e.time))+'</span><span>'+esc(e.label)+'</span></li>').join("")+'</ul>';
  const notes = [];
  if(p.opt_vps_mode) notes.push("/opt/vps is mode "+esc(p.opt_vps_mode)+(p.skillpacks && p.skillpacks.length ? "; "+esc(p.skillpacks.join(", "))+" skillpack"+(p.skillpacks.length===1?"":"s")+" installed." : "; no skillpacks installed."));
  for(const w of p.warnings||[]) notes.push(esc(w)+".");
  const ts = (D.services||{}).watched || [];
  if(ts.some(x=>x.unit==="tailscaled" && x.active==="active")) notes.push("Tailscale service is installed and running.");
  if(p.allowlist_expiry) notes.push("Fail2ban owner allow-list expires "+esc(p.allowlist_expiry)+".");
  h += '<div class="foot-note">'+notes.join("<br>")+'</div>';
  set("prov", h);
}

function procPanel(d){
  const list = ((d.processes||{}).memory || []).slice(0,6);
  set("procb", pill(((d.processes||{}).count ?? "—")+" TOTAL","blue"));
  let h = '<table><thead><tr><th>Process</th><th>User</th><th class="num">RSS</th></tr></thead><tbody>'+list.map(p=>
    '<tr><td>'+esc(p.name)+'</td><td class="muted">'+esc(p.user)+'</td><td class="num">'+mib(p.rss)+' MiB</td></tr>').join("")+'</tbody></table>';
  const z = ((d.processes||{}).memory || []).filter(p=>p.state==="Z").length;
  h += '<div class="foot-note">'+(z ? z+" zombie process"+(z===1?"":"es")+" in the top list." : "Top "+list.length+" by resident memory.")+' Load '+esc((d.load||[])[0])+' on '+esc(info_cores(d))+' cores.</div>';
  set("procs", h);
}

function suggestions(d, D){
  const out = [];
  const u = sys(d,"updates") || {};
  const x = D.updates || {};
  if((u.count||0) > 0 || u.reboot_required){
    out.push(["Update packages"+(u.reboot_required ? " and reboot" : ""), (u.count||0)+" upgrade"+(u.count===1?"":"s")+" pending"+(x.new_kernel ? ", including kernel "+x.new_kernel : "")+(u.reboot_required ? ". A reboot is required"+(x.auto_reboot ? " and the "+rebootTimeET(x.auto_reboot_time)+" auto-reboot can handle it" : "") : "")+"."]);
  }
  const s = D.ssh || {};
  const pwEx = (s.matches||[]).filter(m=>m.effective_password==="yes");
  const pk = s.public_key_logins || {};
  const restrictedPublic = [...new Set((s.matches||[]).filter(m=>/!/.test(m.criteria)).map(m=>m.user))].filter(usr=>pk[usr]);
  if(pwEx.length || restrictedPublic.length){
    const bits = [];
    if(pwEx.length) bits.push(pwEx.map(m=>m.user).filter((v,i,a)=>a.indexOf(v)===i).join(", ")+" can log in with a password over Tailscale");
    if(restrictedPublic.length) bits.push(restrictedPublic.join(", ")+" key logins from outside Tailscale succeed");
    out.push(["Review the SSH exceptions", cap(bits.join("; "))+"."]);
  }
  const dormant = (s.overrides||[]).filter(o=>o.dormant);
  if(dormant.length) out.push(["Clean up dormant SSH overrides", "Remove weaker settings in "+[...new Set(dormant.map(o=>o.file))].join(", ")+" so they cannot take effect if ordering changes."]);
  const f = D.firewall || {};
  const roots = (D.sessions||[]).filter(z=>z.user==="root");
  if((f.active && !f.log_file) || roots.length){
    const bits = [];
    if(f.active && !f.log_file) bits.push("restore /var/log/ufw.log");
    if(roots.length) bits.push("close the old root session"+(roots.length>1?"s":""));
    out.push(["Repair firewall log writing", cap(bits.join("; "))+"."]);
  }
  const failed = ((D.services||{}).failed)||[];
  if(failed.length) out.push(["Fix "+failed.length+" failed service"+(failed.length===1?"":"s"), failed.map(z=>z.unit.replace(/\.service$/,"")).join(", ")+" failed"+(/does not match/.test(failed.map(z=>z.reason).join(" ")) ? " because of a firmware-tool version mismatch" : "")+"."]);
  const missing = (D.tooling||[]).filter(z=>!z.installed && (z.name==="FFmpeg" || z.name==="yt-dlp"));
  if(missing.length) out.push(["Install "+missing.map(z=>z.name).join(" and "), "Needed for the SolSpotify rebuild on this box."]);
  if(!out.length) out.push(["Nothing urgent", "No issues were detected by the automatic checks."]);
  D = Object.assign({}, D, {activity: det(d).activity});
  set("steps", '<ol class="steps">'+out.slice(0,6).map((o,i)=>'<li><span class="n">'+(i+1)+'</span><div><strong>'+esc(o[0])+'</strong><span class="d">'+esc(o[1])+'</span>'+stepCommands(o[0], d, D).map(c=>cmdBlock(c[0], c[1], {destructive:c[2]})).join("")+'</div></li>').join("")+'</ol><div class="foot-note">Commands are for your own SSH terminal. The dashboard never runs them.</div>');
  return out.length;
}

function healthBadge(d, D, steps){
  const el = $("hb");
  const level = (d.health||{}).level || "healthy";
  const failed = (((D.services||{}).failed)||[]).length;
  let cls = "ok", label = "OPERATIONAL";
  if(level==="critical"){ cls="bad"; label="CRITICAL"; }
  else if(level==="warning" || failed || steps>1){ cls=""; label="OPERATIONAL · REVIEW NEEDED"; }
  el.className = "pill "+cls;
  el.innerHTML = '<i class="dot"></i><span>'+label+'</span>';
}

// ---- User activity & sessions, and copyable commands ----
let recentLoginsOpen=true;
document.addEventListener("toggle",e=>{if(e.target && e.target.id==="rl") recentLoginsOpen=e.target.open;},true);
function tlDay(ts){
  if(!ts) return "—";
  return dateFmt.format(new Date(ts*1000))===dateFmt.format(new Date()) ? hm(ts) : t(ts);
}
function act(d){ return det(d).activity || null; }
function idleText(s){
  if(s==null) return "—";
  if(s < 60) return s+"s";
  if(s < 3600) return Math.floor(s/60)+"m";
  if(s < 86400) return Math.floor(s/3600)+"h "+Math.floor(s%3600/60)+"m";
  return Math.floor(s/86400)+"d";
}
function srcBadge(cls){
  return cls==="tailscale" ? pill("Tailscale","cyan") : cls==="public" ? pill("public","amber") : pill("local","");
}
function sessionCard(s){
  const flags = [];
  if(s.root) flags.push(pill("ROOT","red"));
  if(s.uses_sudo) flags.push(pill("using sudo","violet"));
  if(s.idle_seconds!=null && s.idle_seconds>=3600) flags.push(pill("idle "+idleText(s.idle_seconds),"amber"));
  if(s.state && s.state!=="active") flags.push(pill(s.state,""));
  const src = s.source ? '<span class="mono">'+esc(s.source)+'</span> '+srcBadge(s.source_class)+(s.source_owner?' <span class="small">'+esc(s.source_owner)+'</span>':'') : '<span class="muted">'+(s.type==="tmux"?"tmux server (local)":"local")+'</span>';
  const tree = (s.tree||[]).map(p=>esc(p.pid)+" "+esc(p.user)+" "+esc(p.cmd)).join(" · ");
  let h = '<div class="sess'+(s.root?' root':'')+'"'+(s.anchor?' id="'+esc(s.anchor)+'" tabindex="-1"':'')+'>'+
    '<div class="row" style="flex-wrap:wrap"><span><b>'+esc(s.user)+'</b> <span class="mono muted">'+esc(s.tty || "no TTY")+'</span> '+pill(s.type,"blue")+' '+flags.join(" ")+'</span>'+
    '<span class="small">login '+esc(s.started ? t(s.started) : "—")+' · idle '+esc(idleText(s.idle_seconds))+'</span></div>'+
    '<div class="kv"><span class="k">Source</span><span class="v">'+src+'</span></div>'+
    '<div class="kv"><span class="k">Leader PID · foreground</span><span class="v mono">'+esc(s.leader ?? "—")+' · '+esc(s.foreground || "—")+'</span></div>'+
    (tree ? '<div class="tree">'+tree+'</div>' : '')+
    (s.terminate||[]).map((c,i)=>cmdBlock(c, i===0 ? "Terminate this session (ends its processes and disconnects the user)." : "Alternative: kill every process attached to "+s.tty+".", {destructive:true})).join("")+
    '</div>';
  return h;
}
function activityPanel(d){
  const A = act(d);
  if(!A){ setActivity("actsessions", '<div class="empty">Waiting for activity data…</div>'); return; }
  const ss = A.sessions || [];
  const roots = ss.filter(s=>s.root).length;
  setActivity("actb", pill(ss.length+" active session"+(ss.length===1?"":"s"), roots?"red":"green")+(roots?" "+pill(roots+" root","red"):""));
  txt("actcount", "· refreshed about every 15 s");
  const flags = A.flags || [];
  setActivity("actflags", flags.length ? flags.map(f=>{
    const label=esc(f.text.replace(/ since (\d{9,})$/, (m,ts)=>" since "+t(+ts)));
    const target=f.target || (f.text.startsWith("Password login:")?"actpasswords":"actsessions");
    return '<a class="flag '+esc(f.level)+'" href="#'+esc(target)+'" data-target="'+esc(target)+'" title="Show details for this flag">'+label+' <span aria-hidden="true">↓</span></a>';
  }).join("") : '<span class="flag info">No anomalies flagged.</span>');

  const pws=A.password_logins || [];
  const pwError=(A.errors||{}).password_logins;
  let pwHtml='';
  if(pwError) pwHtml+='<div class="error">Password login data unavailable: '+esc(pwError)+'</div>';
  if(pws.length){
    pwHtml+='<table class="pwtable"><thead><tr><th>User</th><th>Source</th><th>Login (ET)</th><th>Logout (ET)</th><th>Duration</th><th>sshd PID · session</th></tr></thead><tbody>'+
      pws.map(p=>{
        const dns=p.reverse_dns || p.source_owner;
        const logout=p.state==="open"?'<span style="color:var(--green)">still open</span>':p.logout?esc(et(p.logout)):'<span class="muted">No logout recorded</span>';
        const dur=p.state==="open"?Math.max(0,Date.now()/1000-p.time):p.duration;
        return '<tr id="'+esc(p.anchor||"")+'" tabindex="-1" class="pwrow"><td><b>'+esc(p.user)+'</b></td>'+
          '<td><span class="mono">'+esc(p.ip)+'</span> '+srcBadge(p.source_class)+'<div class="small pwsub">'+esc(dns||"Reverse DNS unavailable")+(!p.reverse_dns&&p.source_owner?' (Tailscale node)':'')+'</div></td>'+
          '<td>'+esc(et(p.time))+'</td><td>'+logout+'</td><td>'+esc(dur!=null?duration(dur)+(p.state==="open"?" so far":""):"—")+'</td>'+
          '<td class="mono">PID '+esc(p.pid||"—")+(p.session_id?'<div class="pwsub">Session '+esc(p.session_id)+'</div>':'')+'</td></tr>'+
          (p.journal_command?'<tr class="pwcmd"><td colspan="6">'+cmdBlock(p.journal_command,"")+'</td></tr>':'');
      }).join("")+'</tbody></table>';
  } else if(!pwError) pwHtml='<div class="empty">No password logins since boot.</div>';
  // Live open-session duration is updated separately to keep the table stable.
  setActivity("actpasswords",pwHtml);
  setActivity("actsessions", ss.length ? ss.map(sessionCard).join("") : '<div class="empty">No active sessions</div>');

  const acc = A.accounts || [];
  setActivity("actaccounts", acc.length ? '<table><thead><tr><th>User</th><th>UID</th><th>Shell</th><th>Groups</th><th>Privileges</th><th class="num">Keys</th><th>Password</th><th>Created</th></tr></thead><tbody>'+acc.map(u=>
    '<tr id="'+esc(u.anchor||"")+'" tabindex="-1"><td><b>'+esc(u.user)+'</b>'+((A.new_users||[]).includes(u.user)?' '+pill("new","amber"):'')+'</td><td>'+esc(u.uid)+'</td><td class="mono">'+esc(u.shell)+'</td><td class="muted wrap">'+esc((u.groups||[]).join(", "))+'</td><td class="muted">'+esc((u.privileges||[]).join(" + ") || (u.uid<1000?"System account":"Standard"))+'</td><td class="num">'+esc(u.keys)+'</td><td>'+(u.password==="set"?pill("set","amber"):u.password==="locked"?pill("locked","green"):pill(u.password,""))+'</td><td class="small">'+esc(u.created ? t(u.created) : "—")+'</td></tr>').join("")+'</tbody></table><div class="foot-note">Password status from <span class="mono">passwd -S</span> (set / locked / none). Hashes are never read into the dashboard. Created = home directory birth time.</div>' : '<div class="empty">No accounts</div>');

  const last = acc.filter(u=>u.uid===0 || u.uid>=1000);
  const rl = A.recent_logins || [];
  const loginRow=e=>'<tr id="recent-'+esc(e.id||"")+'" tabindex="-1"><td class="small"><b class="login-user">'+esc(e.user)+'</b><div>'+esc(t(e.time))+'</div></td><td>'+authLabel(e)+securityTags(e)+(e.previous_failures?'<div class="small">After '+esc(e.previous_failures)+' failed attempt'+(e.previous_failures===1?'':'s')+' from this IP</div>':'')+'</td><td class="mono">'+esc(e.ip)+'<div>'+srcBadge(e.source_class)+'</div></td></tr>';
  const head='<thead><tr><th>User / time</th><th>Method</th><th>Source</th></tr></thead>';
  const pinnedLogin=rl.filter(priorityEvent);
  const otherLogin=rl.filter(e=>!priorityEvent(e));
  setActivity("actlast", last.map(u=>{
    const l = u.last_login;
    const ev = u.latest_ssh_login || rl.find(e=>e.user===u.user);
    const matched=l && l.auth;
    let h='<div class="kv"><span class="k"><b>'+esc(u.user)+'</b></span><span class="v small">'+(l ? esc(t(l.time))+' · '+esc(l.from)+' '+srcBadge(l.from && /^\d|^[0-9a-f:]+$/i.test(l.from) ? (l.from.startsWith("100.")||l.from.startsWith("fd7a")?"tailscale":"public") : "local") : "never logged in")+'</span></div>';
    if(matched) h+='<div class="foot-note authline">Authentication: '+authLabel(matched)+'</div>';
    if(ev && (!matched || matched.id!==ev.id)) h+='<div class="foot-note authline">Latest SSH login: '+authLabel(ev)+'<div>'+esc(ev.ip)+' · '+esc(t(ev.time))+'</div></div>';
    else if(l && !matched && !ev) h+='<div class="foot-note authline">Authentication: '+authLabel(null)+'</div>';
    return h;
  }).join("") + '<details id="rl"'+(recentLoginsOpen?" open":"")+'><summary>Recent accepted logins ('+rl.length+')</summary>'+
    (rl.length ? '<div class="foot-note">Security-relevant logins since boot are always retained. Password, root, and failed-then-succeeded logins are pinned at the top.</div>'+
      '<div class="tablewrap loginlist" data-scroll="logins"><table>'+head+'<tbody>'+
      (pinnedLogin.length?'<tr class="grouprow"><td colspan="3">Pinned security events</td></tr>'+pinnedLogin.map(loginRow).join("")+'<tr class="grouprow"><td colspan="3">Other retained and recent logins</td></tr>':'')+
      otherLogin.map(loginRow).join("")+'</tbody></table></div>' : '<div class="empty">No accepted SSH logins since boot.</div>')+'</details>');

  const tl = A.timeline || [];
  const desc = e => {
    if(e.kind==="login") return '<b>'+esc(e.user)+'</b> logged in with '+esc(e.method)+(e.fingerprint?' ('+esc(e.key_type)+' '+esc(e.fingerprint)+')':'')+' from <span class="mono">'+esc(e.ip)+'</span> '+srcBadge(e.source_class || "");
    if(e.kind==="logout") return '<b>'+esc(e.user)+'</b> disconnected from <span class="mono">'+esc(e.ip)+'</span>';
    if(e.kind==="sudo") return '<b>'+esc(e.user)+'</b> → '+esc(e.target)+': <span class="mono">'+esc(e.command)+'</span>'+(e.count>1?' <span class="small" title="First occurrence: '+esc(t(e.first_time))+'">×'+esc(e.count)+' · first '+esc(t(e.first_time))+'</span>':'');
    if(e.kind==="failed") return '<b>'+esc(e.user || "(empty user)")+'</b> failed from <span class="mono">'+esc(e.ip)+'</span> · '+esc(e.reason)+(e.count>1?' ×'+e.count:'');
    if(e.kind==="sudo_failed") return '<b>'+esc(e.user)+'</b> sudo failed'+(e.reason?' · '+esc(e.reason):'');
    if(e.kind==="su") return '<b>'+esc(e.user)+'</b> switched to <b>'+esc(e.target)+'</b> with su';
    return esc(e.kind);
  };
  const tlItem=e=>'<li '+(e.id?'id="timeline-'+esc(e.id)+'" tabindex="-1"':'')+(e.time?' title="'+esc(et(e.time))+'"':'')+'><span class="small">'+esc(tlDay(e.time))+'</span><span class="k '+esc(e.kind)+'">'+esc(e.kind.replace("_"," "))+'</span><span class="wrap">'+desc(e)+securityTags(e)+'</span></li>';
  const pinnedTl=tl.filter(priorityEvent);
  const otherTl=tl.filter(e=>!priorityEvent(e));
  setActivity("acttimeline", tl.length ? '<div class="foot-note" style="margin:0 0 6px">Password, root, failed-then-succeeded logins, and switches to root are pinned at the top. Public IP logins are also retained. Repeated identical sudo commands are combined.</div><ul class="tl2" data-scroll="timeline">'+
    (pinnedTl.length?'<li class="grouprow">Pinned security events</li>'+pinnedTl.map(tlItem).join("")+'<li class="grouprow">Other retained and recent activity</li>':'')+
    otherTl.map(tlItem).join("")+'</ul>' : '<div class="empty">No recent events</div>');

  const lr = A.last || [];
  setActivity("actlastlog", lr.length ? '<table><thead><tr><th>User</th><th>TTY</th><th>From</th><th>Login</th><th>Status</th></tr></thead><tbody>'+lr.map(r=>'<tr><td>'+esc(r.user)+'</td><td class="mono">'+esc(r.tty)+'</td><td class="mono">'+esc(r.from)+'</td><td class="small">'+esc(r.login ? t(r.login) : "—")+'</td><td class="small">'+esc(r.status)+'</td></tr>').join("")+'</tbody></table>' : '<div class="empty">No login records</div>');
  if(pendingHash){
    const target=pendingHash; pendingHash="";
    if(target.startsWith("pw-") || target.startsWith("act-") || target.startsWith("recent-") || target.startsWith("timeline-")) revealActivity(target,false);
  }
}

function stepCommands(title, d, D){
  const out = [];
  if(/^Update packages/.test(title)){
    out.push(["sudo apt update && sudo apt full-upgrade -y", "Refresh package lists and install all pending upgrades (safe to rerun).", false]);
    if((sys(d,"updates")||{}).reboot_required) out.push(["sudo reboot", "Reboot into the new kernel. Disconnects every session; skip if the nightly auto-reboot is fine.", true]);
  } else if(/^Review the SSH exceptions/.test(title)){
    out.push(["sudo sshd -T -C user=soli,addr=100.64.0.1,host=localhost | grep -Ei '^(passwordauthentication|allowusers|denyusers)'", "Show what sshd applies to soli from a Tailscale address.", false]);
    out.push(["sudo sshd -T -C user=soli,addr=203.0.113.10,host=localhost | grep -Ei '^(passwordauthentication|allowusers|denyusers)'", "Show what sshd applies to soli from a public address.", false]);
    out.push(["sudo grep -nE 'Match|PasswordAuthentication|DenyUsers' /etc/ssh/sshd_config", "Show the Match blocks for soli at the end of sshd_config.", false]);
  } else if(/^Clean up dormant/.test(title)){
    out.push(["sudo grep -HnE 'PasswordAuthentication|PermitRootLogin|KbdInteractive' /etc/ssh/sshd_config.d/*.conf", "List the override files and their weaker settings.", false]);
    out.push(["sudo mkdir -p /root/ssh-overrides-backup && sudo cp -a /etc/ssh/sshd_config.d/50-cloud-init.conf /etc/ssh/sshd_config.d/99-panelzy.conf /root/ssh-overrides-backup/ && sudo rm -f /etc/ssh/sshd_config.d/50-cloud-init.conf /etc/ssh/sshd_config.d/99-panelzy.conf && sudo sshd -t && sudo systemctl reload ssh", "Back up, then remove the two dormant override files, test the config, and reload sshd. Keep your current session open until a new login works.", true]);
  } else if(/^Repair firewall/.test(title)){
    const f = D.firewall || {};
    if(f.active && !f.log_file) out.push(["sudo touch /var/log/ufw.log && sudo chown syslog:adm /var/log/ufw.log && sudo chmod 0640 /var/log/ufw.log && sudo systemctl restart rsyslog && ls -l /var/log/ufw.log", "Create /var/log/ufw.log owned by syslog so rsyslog can write it, then restart rsyslog.", false]);
    for(const s of ((D.activity||{}).sessions||[]).filter(s=>s.root)){
      for(const c of s.terminate||[]) out.push([c, "Terminate the open root session "+(s.tty||s.logind_id||"")+".", true]);
    }
  } else if(/^Fix .* failed service/.test(title)){
    const failed = ((D.services||{}).failed)||[];
    if(failed.some(f=>/^fwupd/.test(f.unit))){
      out.push(["sudo apt install --only-upgrade -y fwupd libfwupd2 && sudo systemctl reset-failed fwupd.service fwupd-refresh.service && sudo systemctl restart fwupd.service; systemctl --failed", "Upgrade fwupd so it matches libfwupd2, clear the failed state, and list any remaining failed units.", false]);
    }
    for(const f of failed.filter(f=>!/^fwupd/.test(f.unit))){
      out.push(["systemctl status "+f.unit+" --no-pager; journalctl -u "+f.unit+" -b --no-pager | tail -n 30", "Inspect why "+f.unit+" failed.", false]);
    }
  } else if(/^Install FFmpeg/.test(title) || /^Install yt-dlp/.test(title)){
    out.push(["sudo apt install -y ffmpeg", "Install FFmpeg from Ubuntu's repository (needed by SolSpotify).", false]);
  }
  return out;
}

// ---- Fail2ban panel (display only; commands are copy-only) ----
function f2bDur(s){
  if(s==null) return "—";
  s=Math.round(s);
  if(s<0 || s>=10**9) return "permanent";
  // Ban lengths can be a few seconds off a round value (for example 3602).
  const near=(unit)=>Math.abs(s-Math.round(s/unit)*unit)<=5 && Math.round(s/unit)>=1;
  if(s>=604800 && near(604800)) return Math.round(s/604800)+"w";
  if(s>=86400 && near(86400)) return Math.round(s/86400)+"d";
  if(s>=3600 && near(3600)) return Math.round(s/3600)+"h";
  if(s>=60 && near(60)) return Math.round(s/60)+"m";
  if(s>=86400) return Math.round(s/86400)+"d";
  if(s>=3600) return Math.round(s/3600)+"h";
  if(s>=60) return Math.floor(s/60)+"m "+(s%60)+"s";
  return s+"s";
}
const F2B_VISIBLE=18;
let f2bExpanded=false, f2bSettingsOpen=false, f2bLast=null;
function f2bTip(b){
  if(b.banned_at==null) return b.ip+"\nBan time unavailable";
  let expiry="unknown";
  if(b.until) expiry=et(b.until);
  else if(b.bantime==null) expiry="never (permanent)";
  return b.ip+"\nBanned: "+et(b.banned_at)+"\nBan length: "+f2bDur(b.bantime)+"\nExpires: "+expiry;
}
function fail2banPanel(d, D){
  const F = D.fail2ban_jails;
  if(!F){ set("f2b", '<div class="empty">Waiting for details…</div>'); return; }
  if(!F.active){
    set("f2bb", pill("INACTIVE","red"));
    set("f2b", '<div class="note">fail2ban is not running or its status could not be read.'+(F.error?' '+esc(F.error):'')+'</div>'+cmdBlock("sudo fail2ban-client status",""));
    return;
  }
  const order=["sshd","sshd-slow","recidive"];
  const rank=j=>order.includes(j.jail)?order.indexOf(j.jail):order.length;
  const jails=(F.jails||[]).slice().sort((a,b)=>rank(a)-rank(b));
  const bannedNow = jails.reduce((a,j)=>a+(j.current_banned||0),0);
  set("f2bb", pill(jails.length+" jail"+(jails.length===1?"":"s"), "")+" "+pill(bannedNow+" banned now", bannedNow?"amber":"green"));
  let h = '<div class="tablewrap"><table class="f2btable"><thead><tr><th>Jail</th><th class="num">Banned now / total</th><th class="num">Failed now</th><th class="num">Max retry</th><th>Find time</th><th>Ban time</th><th>Increment</th></tr></thead><tbody>'+
    jails.map(j=>{
      const tip=j.increment===true?"Repeat bans increase"+(j.increment_factor?" by a factor of "+j.increment_factor:"")+(j.increment_maxtime!=null?", up to "+f2bDur(j.increment_maxtime):""):"Ban increment";
      return '<tr><td class="mono"><b>'+esc(j.jail)+'</b></td><td class="num">'+esc(j.current_banned)+' / '+esc(j.total_banned)+'</td><td class="num">'+esc(j.current_failed)+'</td><td class="num">'+esc(j.maxretry==null?"—":j.maxretry)+'</td><td>'+esc(f2bDur(j.findtime))+'</td><td>'+esc(f2bDur(j.bantime))+'</td><td title="'+esc(tip)+'" class="'+(j.increment===true?"green":j.increment===false?"amber":"muted")+'">'+(j.increment===true?"on"+(j.increment_maxtime!=null?' <span class="muted">· max '+esc(f2bDur(j.increment_maxtime))+'</span>':""):j.increment===false?"off":"—")+'</td></tr>';
    }).join("")+'</tbody></table></div>';
  const names = jails.map(j=>j.jail);
  const missing = order.filter(n=>!names.includes(n));
  if(missing.length) h += '<div class="note">Expected VPSsetup jail'+(missing.length===1?"":"s")+' not running: <span class="mono">'+missing.map(esc).join(", ")+'</span>.</div>';

  const total=jails.reduce((a,j)=>a+(j.banned||[]).length,0);
  // Share the visible chips across jails so every jail with bans is represented.
  const limits=jails.map(()=>0);
  if(f2bExpanded || total<=F2B_VISIBLE) jails.forEach((j,i)=>limits[i]=(j.banned||[]).length);
  else {
    for(let shown=0;shown<F2B_VISIBLE;){
      for(let i=0;i<jails.length && shown<F2B_VISIBLE;i++){
        if(limits[i]<(jails[i].banned||[]).length){limits[i]++;shown++;}
      }
    }
  }
  if(total){
    h += '<div class="f2bbans'+(f2bExpanded?' expanded':'')+'">';
    jails.forEach((j,i)=>{
      const rows=j.banned||[];
      if(!rows.length) return;
      h += '<div class="f2bgroup"><span class="f2bjail">'+esc(j.jail)+' <span class="muted">('+rows.length+')</span></span><div class="f2bchips">'+
        rows.slice(0,limits[i]).map(b=>'<code class="f2bip" title="'+esc(f2bTip(b))+'">'+esc(b.ip)+'</code>').join("")+'</div></div>';
    });
    h += '</div>';
    if(total>F2B_VISIBLE) h += '<button type="button" class="f2bmore" data-f2b="more" aria-expanded="'+f2bExpanded+'">'+(f2bExpanded?"Show fewer":"+"+(total-F2B_VISIBLE)+" more")+'</button>';
  } else h += '<div class="f2bnone">No addresses currently banned.</div>';

  h += '<div class="f2bcommands">'+cmdBlock("sudo fail2ban-client set <jail> unbanip <ip>","")+cmdBlock("sudo fail2ban-client status <jail>","")+'</div>';

  // Allow-list: every jail should ignore the same full union.
  const lists=jails.map(j=>(j.ignoreip||[]).slice().sort().join(" "));
  const same=lists.every(l=>l===lists[0]);
  h += '<div class="f2bmeta"><details class="f2bsettings" data-f2b="settings"'+(f2bSettingsOpen?" open":"")+'>'+
    '<summary>Ignore list &amp; journal match'+(same?"":' <span class="amber">· ignore list differs per jail</span>')+'</summary>'+
    '<div class="f2bsettingsbody">';
  if(same && jails.length) h += '<div>Ignore list (all jails): <span class="mono">'+esc((jails[0].ignoreip||[]).join(", ")||"—")+'</span></div>';
  else if(jails.length) h += jails.map(j=>'<div>'+esc(j.jail)+' ignore list: <span class="mono">'+esc((j.ignoreip||[]).join(", ")||"—")+'</span></div>').join("");
  for(const j of jails) if(j.journalmatch) h += '<div>'+esc(j.jail)+' journal match: <span class="mono">'+esc(j.journalmatch)+'</span></div>';
  if(jails.some(j=>j.ban_times===false && (j.banned||[]).length)) h += '<div>Ban times are not available from this fail2ban version.</div>';
  h += '</div></details><span>Replace &lt;jail&gt; and &lt;ip&gt; in your SSH terminal. The dashboard never runs commands. Refreshed about every 15 s'+(F.version?" · fail2ban "+esc(F.version):"")+(total?" · Hover an IP for times (ET)":"")+'.</span></div>';
  set("f2b", h);
}
document.addEventListener("click",e=>{
  const btn=e.target.closest('#f2b [data-f2b="more"]');
  if(!btn) return;
  f2bExpanded=!f2bExpanded;
  if(f2bLast) fail2banPanel(f2bLast.d,f2bLast.D);
  const next=document.querySelector('#f2b [data-f2b="more"]');
  if(next) next.focus({preventScroll:true});
});
document.addEventListener("toggle",e=>{
  if(e.target.matches && e.target.matches('#f2b details[data-f2b="settings"]')) f2bSettingsOpen=e.target.open;
},true);

function render(d){
  const D = det(d);
  header(d, D); cards(d, D);
  try{ activityPanel(d); }catch(e){ console.error(e); }
  sshPanel(d, D); fwPanel(d, D); svcPanel(d, D);
  try{ f2bLast={d, D}; fail2banPanel(d, D); }catch(e){ console.error(e); }
  usersPanel(d, D); updPanel(d, D); toolsPanel(D);
  provPanel(D); procPanel(d);
  const n = suggestions(d, D);
  healthBadge(d, D, n);
  const c = ((d.system||{}).details||{}).time;
  txt("updated", "Details refreshed "+(c ? t(c) : "—")+" · slow data cached up to 5 min · Memory in MiB · Read-only");
}

let source=null,lastReceived=0;
function connection(state){
  const el=$("connection");
  if(state==="live"){el.className="badge live";el.innerHTML='<i class="dot"></i>Live';}
  else{el.className="badge red";el.innerHTML='<i class="dot"></i>Reconnecting';}
}
function toLogin(){ location.replace("/login?next="+encodeURIComponent(location.pathname)); }
function connect(){
  if(source)source.close();
  source=new EventSource("/events");
  source.addEventListener("status",e=>{
    try{render(JSON.parse(e.data));lastReceived=Date.now();connection("live");}
    catch(err){console.error(err);}
  });
  source.addEventListener("logout", toLogin);
  source.onerror=()=>{
    connection("lost");
    fetch("/api/status",{cache:"no-store"}).then(r=>{if(r.status===401)toLogin();}).catch(()=>{});
  };
}
function clock(){
  const now=new Date();
  txt("clock", dateFmt.format(now)+" · "+timeFmt.format(now));
  if(lastReceived && Date.now()-lastReceived>12000)connection("lost");
}
clock();setInterval(clock,1000);
connect();
