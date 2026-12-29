"use strict";
const $ = id => document.getElementById(id);
const esc = v => String(v ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const TZ = "America/New_York";
const timeFmt = new Intl.DateTimeFormat("en-US", {timeZone:TZ,hour:"numeric",minute:"2-digit",second:"2-digit",timeZoneName:"short"});
const dateFmt = new Intl.DateTimeFormat("en-US", {timeZone:TZ,weekday:"short",month:"short",day:"numeric",year:"numeric"});
const shortFmt = new Intl.DateTimeFormat("en-US", {timeZone:TZ,month:"short",day:"numeric",hour:"numeric",minute:"2-digit",second:"2-digit",timeZoneName:"short"});
function fmtTime(t){return t ? shortFmt.format(new Date(t*1000)) : "—";}
function bytes(n){
 if(n == null || !Number.isFinite(Number(n))) return "—";
 n=Number(n); const u=["B","KiB","MiB","GiB","TiB"]; let i=0;
 while(Math.abs(n)>=1024 && i<u.length-1){n/=1024;i++;}
 return (i===0?n.toFixed(0):n>=100?n.toFixed(0):n.toFixed(1))+" "+u[i];
}
function rate(n){return bytes(n)+"/s";}
function duration(s){
 s=Math.floor(s||0); const d=Math.floor(s/86400),h=Math.floor(s%86400/3600),m=Math.floor(s%3600/60);
 if(d) return d+"d "+h+"h";
 if(h) return h+"h "+m+"m";
 return m+"m "+(s%60)+"s";
}
function ago(t){
 if(!t) return "—";
 const s=Math.max(0,Date.now()/1000-t);
 if(s<60)return Math.floor(s)+"s ago";
 if(s<3600)return Math.floor(s/60)+"m ago";
 if(s<86400)return Math.floor(s/3600)+"h ago";
 return Math.floor(s/86400)+"d ago";
}
function set(id,html){const el=$(id);if(el && el.innerHTML!==html)el.innerHTML=html;}
function txt(id,v){$(id).textContent=v;}
function levelColor(p,base){return p>=95?"var(--red)":p>=85?"var(--amber)":base;}
function bar(p,color){
 const v=Math.max(0,Math.min(100,Number(p)||0));
 return '<div class="bar"><i style="width:'+v+'%;--accent:'+levelColor(v,color)+'"></i></div>';
}
function chart(series,fixedMax){
 const w=320,h=64;
 const lengths=series.map(s=>s.values.length);
 const maxLen=Math.max(2,...lengths);
 const max=fixedMax || Math.max(1024,...series.flatMap(s=>s.values))*1.15;
 let paths="";
 for(const s of series){
   const vals=s.values.length?s.values:[0];
   const pts=vals.map((v,i)=>{
     const x=vals.length===1?w:i*(w/(vals.length-1));
     const y=h-3-(Math.max(0,Math.min(max,v))/max)*(h-7);
     return x.toFixed(1)+","+y.toFixed(1);
   });
   if(pts.length===1)pts.unshift("0,"+pts[0].split(",")[1]);
   const line=pts.map((p,i)=>(i?"L":"M")+p).join(" ");
   paths+='<path d="'+line+' L'+w+','+h+' L0,'+h+' Z" fill="'+s.color+'" opacity=".10"/>';
   paths+='<path d="'+line+'" fill="none" stroke="'+s.color+'" stroke-width="1.8" vector-effect="non-scaling-stroke" stroke-linejoin="round" stroke-linecap="round"/>';
 }
 return '<svg class="chart" viewBox="0 0 '+w+' '+h+'" preserveAspectRatio="none" role="img" aria-label="Recent trend"><path d="M0 16H320 M0 32H320 M0 48H320 M0 63H320" stroke="#ffffff0b" fill="none"/>'+paths+'</svg>';
}
function empty(s){return '<div class="empty">'+esc(s)+'</div>';}
function section(d,key){
 const s=(d.system||{})[key];
 if(!s)return {data:null,error:'<div class="error">Waiting for system data…</div>'};
 return {data:s.data,error:s.error?'<div class="error">'+esc("Collection error: "+s.error)+'</div>':""};
}
function unavailable(s){return s.error+empty("Data unavailable");}
function table(headers,rows){
 return '<table><thead><tr>'+headers.map(h=>typeof h==="string"?'<th>'+h+'</th>':'<th class="num">'+h[0]+'</th>').join("")+'</tr></thead><tbody>'+rows.join("")+'</tbody></table>';
}
const opened=new Set();
document.addEventListener("toggle",e=>{
 const el=e.target;
 if(el.tagName==="DETAILS" && el.id){if(el.open)opened.add(el.id);else opened.delete(el.id);}
},true);
function details(id,summary,body){
 return '<details id="'+id+'"'+(opened.has(id)?' open':'')+'><summary>'+esc(summary)+'</summary>'+body+'</details>';
}
function procTable(list,memTotal,mode){
 if(!list.length)return empty("No processes");
 return table(["Process","User",["PID"],["CPU"],["Memory"]],list.map(p=>
 '<tr><td title="'+esc(p.name)+'"><span class="mono" style="color:var(--text)">'+esc(p.name)+'</span></td><td class="muted">'+esc(p.user)+'</td><td class="num muted">'+p.pid+'</td><td class="num '+(mode==="cpu"?"cyan":"")+'">'+p.cpu.toFixed(1)+'%</td><td class="num '+(mode==="mem"?"violet":"")+'">'+bytes(p.rss)+'</td></tr>'));
}

function render(d){
 if(!d || !d.info)return;
 const h=d.health, colors={healthy:"green",warning:"amber",critical:"red"};
 const labels={healthy:"Healthy",warning:"Needs attention",critical:"Critical"};
 $("health").className="health "+h.level+"-state";
 set("health",'<strong class="'+colors[h.level]+'"><i class="dot"></i> '+labels[h.level]+'</strong>'+
 (h.issues.length?h.issues.map(i=>'<span class="chip">'+esc(i.message)+'</span>').join(""):'<span class="muted">All monitored systems are operating normally.</span>'));
 txt("info",d.info.hostname+"  ·  "+d.info.os+"  ·  Kernel "+d.info.kernel);
 set("cpu",d.cpu.percent.toFixed(1)+"<small>%</small>");
 txt("cpucores",d.info.cores+" cores");
 txt("cpudetail","Load "+d.load.map(x=>x.toFixed(2)).join(" / "));
 set("mem",d.memory.percent.toFixed(1)+"<small>%</small>");
 txt("memdetail",bytes(d.memory.used)+" used of "+bytes(d.memory.total));
 const primary=d.network.find(n=>n.default)||d.network[0];
 if(primary){
   const r=rate(primary.rx_rate).split(" ");
   set("net",esc(r[0])+"<small>↓ "+esc(r[1])+"</small>");
   txt("netdetail","↑ "+rate(primary.tx_rate)+" transmit");
   txt("primaryif",primary.name);
 }
 set("cpuchart",chart([{values:d.history.cpu,color:"#22d3ee"}],100));
 set("memchart",chart([{values:d.history.memory,color:"#a78bfa"}],100));
 set("netchart",chart([{values:d.history.rx,color:"#34d399"},{values:d.history.tx,color:"#a78bfa"}]));
 const up=duration(d.uptime).split(" ");
 txt("uptime",up.slice(0,2).join(" "));
 txt("booted","Booted "+fmtTime(d.time-d.uptime));
 txt("proccount",d.processes.count+" processes");
 ["l1","l5","l15"].forEach((id,i)=>txt(id,d.load[i].toFixed(2)));

 txt("cpumodel",d.info.cpu_model);
 set("cores",'<div class="cores">'+d.cpu.cores.map((c,i)=>
 '<div class="core"><div class="row"><span class="small">Core '+i+'</span><strong class="cyan">'+c.toFixed(1)+'%</strong></div>'+bar(c,"var(--cyan)")+'</div>').join("")+'</div>'+
 '<div class="row small"><span>Total utilization</span><span>'+d.cpu.percent.toFixed(1)+'%</span></div>'+bar(d.cpu.percent,"linear-gradient(90deg,#22d3ee,#60a5fa)")+
 '<div class="row small"><span>Running processes</span><span>'+d.processes.count+'</span></div>');

 const m=d.memory;
 set("memory",'<div class="row"><span>Physical memory</span><strong class="violet">'+m.percent.toFixed(1)+'%</strong></div>'+bar(m.percent,"var(--violet)")+
 '<div class="memstats"><div><strong>'+bytes(m.used)+'</strong><span class="small">Used</span></div><div><strong>'+bytes(m.available)+'</strong><span class="small">Available</span></div><div><strong>'+bytes(m.cached)+'</strong><span class="small">Cache / buffers</span></div></div>'+
 '<div class="swap"><div class="row"><span>Swap</span><strong class="amber">'+m.swap_percent.toFixed(1)+'%</strong></div>'+bar(m.swap_percent,"#f59e0b")+
 '<div class="small">'+(m.swap_total?bytes(m.swap_used)+" used of "+bytes(m.swap_total):"No swap configured")+'</div></div>');

 txt("diskcount",d.disks.length+" mounted");
 set("disks",d.disks.length?d.disks.map((x,i)=>
 '<div class="disk"><div class="row"><span><strong class="mono" style="font-size:13px">'+esc(x.mount)+'</strong> <span class="small">'+esc(x.fs)+'</span></span><strong>'+x.percent.toFixed(1)+'%</strong></div>'+
 bar(x.percent,["var(--blue)","#2dd4bf","#818cf8"][i%3])+
 '<div class="row small"><span>'+bytes(x.used)+" / "+bytes(x.total)+'</span><span>'+bytes(x.available)+' free</span></div></div>').join(""):empty("No filesystems found"));

 set("network",d.network.map(n=>{
 const upState=n.state==="up"||(n.name!=="lo"&&n.state==="unknown")||n.name==="tailscale0";
 return '<article class="card net"><div class="row"><strong class="mono '+(n.name==="tailscale0"?"violet":"")+'">'+esc(n.name)+'</strong><span class="small '+(upState?"green":"muted")+'">'+esc(n.name==="lo"?"loopback":n.name==="tailscale0"?"Tailscale":n.state)+'</span></div>'+
 '<div class="addr" title="'+esc(n.addresses.join(", "))+'">'+esc(n.addresses[0]||"No address")+'</div>'+
 '<div class="rates"><div class="cyan">↓ '+rate(n.rx_rate)+'</div><div class="violet">↑ '+rate(n.tx_rate)+'</div></div>'+
 chart([{values:n.history.rx,color:"#22d3ee"},{values:n.history.tx,color:"#a78bfa"}])+
 '<div class="statrow"><span title="Total received">↓ '+bytes(n.rx)+'</span><span title="Total transmitted">↑ '+bytes(n.tx)+'</span><span title="Errors / dropped packets since boot">'+n.errors+' err · '+n.drops+' drop</span></div></article>';
 }).join(""));

 set("proccpu",procTable(d.processes.cpu,m.total,"cpu"));
 set("procmem",procTable(d.processes.memory,m.total,"mem"));
 try{renderActivity(d);}catch(e){console.error(e);}
 txt("collected",d.system.collected?"System data collected "+fmtTime(d.system.collected):"Waiting for system data");
 txt("updated","Last update "+fmtTime(d.time));

 const f=section(d,"failed_units");
 if(f.data){
 set("services",f.error+(f.data.length?
 '<div class="label" style="margin-bottom:5px"><span>Failed systemd units</span><span class="amber">'+f.data.length+'</span></div>'+
 f.data.map(u=>'<div class="item"><div><div class="name amber mono">'+esc(u.unit)+'</div><div class="small">'+esc(u.description)+'</div></div><span class="tag public">'+esc(u.sub)+'</span></div>').join(""):
 '<div class="green" style="margin-bottom:8px">● No failed systemd units</div>'));
 }else set("services",unavailable(f));

 const u=section(d,"updates");
 if(u.data){
 const x=u.data;
 let html='<div style="margin-top:14px">'+u.error;
 if(x.reboot_required)html+='<div class="notice"><strong>↻ Reboot required</strong>'+(x.reboot_packages.length?'<div>'+esc(x.reboot_packages.join(", "))+'</div>':'')+'</div>';
 else html+='<div class="small green" style="margin-bottom:12px">● No reboot required</div>';
 html+='<div class="stats"><div><strong class="blue">'+x.count+'</strong><span>Pending updates</span></div><div><strong class="'+(x.security?"red":"green")+'">'+x.security+'</strong><span>Security</span></div><div><strong class="muted">'+x.held.length+'</strong><span>Held packages</span></div></div>';
 if(x.packages.length || x.held.length){
 html+=details("update-details","Show pending updates",'<div class="tablewrap scroll">'+table(["Package","Available"],x.packages.map(p=>'<tr><td title="'+esc(p.old+" → "+p.new)+'">'+esc(p.name)+(p.security?' <span class="tag public">security</span>':'')+'</td><td class="mono muted">'+esc(p.new)+'</td></tr>'))+'</div>'+(x.held.length?'<div class="small">Held: '+esc(x.held.join(", "))+'</div>':''));
 }
 set("updates",html+'</div>');
 }else set("updates",unavailable(u));

 const dk=section(d,"docker");
 if(dk.data){
 set("docker",dk.error+(dk.data.length? '<div class="tablewrap scroll">'+table(["Container","Image","Status"],dk.data.map(c=>
 '<tr><td>'+esc(c.name)+'</td><td class="muted truncate" title="'+esc(c.image)+'">'+esc(c.image)+'</td><td class="'+(c.state==="running"?"green":"muted")+'" title="'+esc(c.ports)+'">'+esc(c.status||c.state)+'</td></tr>'))+'</div>':empty("No Docker containers")));
 }else set("docker",unavailable(dk));

 const p=section(d,"ports");
 if(p.data){
 txt("portcount",p.data.length+" sockets");
 set("ports",p.error+(p.data.length?table(["Port","Process / service","Bind address"],p.data.map(x=>
 '<tr><td><strong>'+esc(x.port)+'</strong><div class="small">'+esc(x.proto)+'</div></td><td class="mono portcell">'+esc(x.process)+'</td><td class="mono portcell" title="'+esc(x.address)+'"><div>'+esc(x.address.split("%")[0])+'</div>'+(x.address.includes("%")?'<span class="small">'+esc(x.address.split("%")[1])+' </span>':'')+'<span class="tag '+esc(x.scope)+'">'+(x.scope==="public"?"external / all":esc(x.scope))+'</span></td></tr>')):empty("No listening ports")));
 }else set("ports",unavailable(p));

 const t=section(d,"tailscale");
 if(t.data){
 const x=t.data;
 set("tsbadge",'<span class="chip '+(x.state==="Running"?"green":"red")+'">'+esc(x.state)+'</span>');
 const peer=n=>'<div class="peer"><i class="dot '+(n.online?"green":"muted")+'"></i><div class="pname" title="'+esc(n.dns||n.name)+'"><div style="overflow:hidden;text-overflow:ellipsis">'+esc(n.name)+'</div><div class="small mono">'+esc(n.ip)+'</div></div><span class="small" title="'+esc(n.online?"Online":fmtTime(n.last_seen))+'">'+esc(n.online?n.os:ago(n.last_seen))+'</span></div>';
 const online=x.peers.filter(n=>n.online),offline=x.peers.filter(n=>!n.online);
 set("tailscale",t.error+'<div class="row" style="margin-bottom:12px"><div><div class="name mono cyan">'+esc(x.self.dns||x.self.name)+'</div><div class="small mono">'+esc(x.self.ip)+'</div></div></div>'+
 '<div class="stats" style="grid-template-columns:repeat(2,1fr)"><div><strong class="green">'+x.online+'</strong><span>Peers online</span></div><div><strong class="muted">'+offline.length+'</strong><span>Peers offline</span></div></div>'+
 (x.health.length?'<div class="notice">'+esc(x.health.join("; "))+'</div>':'')+
 '<div class="peerlist">'+online.map(peer).join("")+'</div>'+
 (offline.length?details("offline-peers","Show "+offline.length+" offline peers",'<div class="peerlist">'+offline.map(peer).join("")+'</div>'):""));
 }else {set("tsbadge","");set("tailscale",unavailable(t));}

 const s=section(d,"ssh");
 if(s.data){
 const x=s.data, max=Math.max(1,...x.hourly);
 set("ssh",s.error+'<div class="stats"><div><strong class="red">'+x.last_hour+'</strong><span>Last hour</span></div><div><strong class="red">'+x.last_24h+'</strong><span>Last 24 hours</span></div><div><strong>'+x.last_7d+'</strong><span>Last 7 days</span></div></div>'+
 '<div class="small">'+x.unique_24h+' unique source '+(x.unique_24h===1?"address":"addresses")+' in 24 hours · hourly attempts</div>'+
 '<div class="hours">'+x.hourly.map((v,i)=>'<i class="'+(v?"":"zero")+'" style="height:'+(v?Math.max(8,v/max*100):5)+'%" title="'+esc((24-i)+"–"+(23-i)+" hours ago: "+v)+'"></i>').join("")+'</div><div class="row small" style="margin-bottom:12px"><span>24h ago</span><span>Now</span></div>'+
 (x.recent.length?'<div class="tablewrap">'+table(["Time (ET)","Source","User","Reason"],x.recent.map(e=>'<tr><td class="muted">'+esc(fmtTime(e.time))+'</td><td class="mono">'+esc(e.ip)+'</td><td>'+esc(e.user||"(empty)")+'</td><td class="amber">'+esc(e.reason)+'</td></tr>'))+'</div>':empty("No failed SSH attempts in the last 7 days")));
 }else set("ssh",unavailable(s));

 const b=section(d,"fail2ban");
 if(b.data){
 const count=b.data.reduce((a,j)=>a+j.current_banned,0);
 set("banbadge",'<span class="chip amber">'+count+' currently banned</span>');
 set("fail2ban",b.error+(b.data.length?b.data.map(j=>
 '<div style="margin-bottom:16px"><div class="row" style="margin-bottom:10px"><strong class="mono">'+esc(j.jail)+'</strong><span class="small">Jail</span></div>'+
 '<div class="stats" style="grid-template-columns:repeat(4,1fr)"><div><strong class="amber">'+j.current_banned+'</strong><span>Banned now</span></div><div><strong>'+j.total_banned+'</strong><span>Total bans</span></div><div><strong>'+j.current_failed+'</strong><span>Current failures</span></div><div><strong>'+j.total_failed+'</strong><span>Total failures</span></div></div>'+
 (j.ips.length?'<div style="display:flex;gap:6px;flex-wrap:wrap">'+j.ips.map(ip=>'<span class="chip mono">'+esc(ip)+'</span>').join("")+'</div>':'<div class="small">No addresses currently banned.</div>')+'</div>').join(""):empty("No active jails")));
 }else {set("banbadge","");set("fail2ban",unavailable(b));}
}

let source=null,lastReceived=0;
function toLogin(){location.replace("/login?next="+encodeURIComponent(location.pathname));}
function connection(state){
 const el=$("connection");
 if(state==="live"){el.className="badge live";el.innerHTML='<i class="dot"></i>Live';}
 else if(state==="paused"){el.className="badge muted";el.innerHTML='<i class="dot"></i>Paused';}
 else{el.className="badge red";el.innerHTML='<i class="dot"></i>Reconnecting';}
}
function connect(){
 if(source)source.close();
 source=new EventSource("/events");
 source.addEventListener("status",e=>{
 try{render(JSON.parse(e.data));lastReceived=Date.now();connection("live");}
 catch(err){console.error(err);}
 });
 source.addEventListener("logout",toLogin);
 source.onerror=()=>{
  connection("lost");
  fetch("/api/status",{cache:"no-store"}).then(r=>{if(r.status===401)toLogin();}).catch(()=>{});
 };
}
function clock(){
 const now=new Date();
 txt("clock",timeFmt.format(now));
 txt("date",dateFmt.format(now)+" · New York");
 if(lastReceived && Date.now()-lastReceived>12000)connection("lost");
}
clock();setInterval(clock,1000);
if(window.__DASHBOARD_SAMPLE__){render(window.__DASHBOARD_SAMPLE__);connection("live");}
else connect();

// ---- User activity summary (overview) ----
function ovIdle(s){ if(s==null) return "—"; if(s<60) return s+"s"; if(s<3600) return Math.floor(s/60)+"m"; return Math.floor(s/3600)+"h "+Math.floor(s%3600/60)+"m"; }
function ovSrc(cls){ return cls==="tailscale" ? '<span class="tag tailscale">Tailscale</span>' : cls==="public" ? '<span class="tag public">public</span>' : '<span class="tag local">local</span>'; }
function renderActivity(d){
 const A=((((d.system||{}).details||{}).data)||{}).activity;
 if(!A){ set("ovsessions", empty("Waiting for activity data…")); return; }
 const ss=A.sessions||[];
 const roots=ss.filter(s=>s.root).length;
 set("ovactb", '<span class="chip '+(roots?"red":"green")+'">'+ss.length+' active session'+(ss.length===1?"":"s")+(roots?" · "+roots+" root":"")+'</span>');
 const flags=A.flags||[];
 set("ovflags", flags.length?flags.map(f=>'<a class="flag '+esc(f.level)+'" href="/details#'+esc(f.target||"activity")+'" title="Show details for this flag" style="text-decoration:none;cursor:pointer">'+esc(f.text.replace(/ since (\d{9,})$/,(m,ts)=>" since "+fmtTime(+ts)))+'</a>').join(""):'<span class="flag info">No anomalies flagged.</span>');
 set("ovsessions", ss.length?table(["User","TTY","Type","Source","Login","Idle","Foreground"], ss.map(s=>
  '<tr'+(s.root?' class="red"':'')+'><td><b>'+esc(s.user)+'</b>'+(s.root?' <span class="tag">root</span>':'')+(s.uses_sudo?' <span class="tag">sudo</span>':'')+'</td><td class="mono">'+esc(s.tty||"—")+'</td><td>'+esc(s.type)+'</td><td>'+(s.source?'<span class="mono">'+esc(s.source)+'</span> '+ovSrc(s.source_class)+(s.source_owner?'<div class="small">'+esc(s.source_owner)+'</div>':''):ovSrc("local"))+'</td><td class="small">'+esc(s.started?fmtTime(s.started):"—")+'</td><td>'+esc(ovIdle(s.idle_seconds))+'</td><td class="mono truncate" title="'+esc(s.foreground||"")+'">'+esc(s.foreground||"—")+'</td></tr>')):empty("No active sessions"));
 const cmds=[];
 for(const s of ss.filter(s=>s.root)) for(const c of (s.terminate||[]).slice(0,1)) cmds.push(cmdBlock(c,"Terminate the open root session "+(s.tty||s.logind_id||"")+".",{destructive:true}));
 set("ovcmds", cmds.join(""));
}
