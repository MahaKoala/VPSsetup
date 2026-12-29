// Render the Fail2ban panel with sample data. No server is contacted.
const fs=require('fs'),vm=require('vm'),assert=require('assert');
const dir=process.argv[2], src=fs.readFileSync(dir+'/details.js','utf8');
const els={},listeners={};
const document={
 getElementById:id=>(els[id]||={innerHTML:""}),
 addEventListener:(n,f)=>{(listeners[n]||=[]).push(f);},
 querySelector:()=>null
};
const ctx={document,console,Intl,Date};ctx.window=ctx;vm.createContext(ctx);
vm.runInContext(fs.readFileSync(dir+'/copy.js','utf8'),ctx);
const part=(a,b)=>src.slice(src.indexOf(a),src.indexOf(b));
vm.runInContext([
 part('const $ = id','const activityHTML'),
 'function pill(t,c){return "<span>"+esc(t)+"</span>";}',
 part('const fullET=','function authLabel'),
 part('// ---- Fail2ban panel','function render(d){')
].join('\n'),ctx);
const start=Date.UTC(2026,11,29,19,0,0)/1000;
function fixture(counts){
 return {fail2ban_jails:{active:true,version:"1.0.2",jails:["recidive","sshd-slow","sshd"].map(name=>{
  const n=counts[name]||0;
  return {jail:name,current_banned:n,total_banned:n+2,current_failed:1,maxretry:5,
   findtime:name==="sshd"?600:86400,bantime:name==="sshd"?3600:604800,
   increment:name!=="recidive",increment_maxtime:2419200,ignoreip:["127.0.0.1/8"],
   journalmatch:name==="sshd"?"_SYSTEMD_UNIT=ssh.service":null,ban_times:true,
   banned:Array.from({length:n},(_,i)=>({ip:"192.0.2."+(i+1),banned_at:start,bantime:3600,until:start+3600}))};
 })}};
}
const chips=s=>(s.match(/class="f2bip"/g)||[]).length;
function render(D){ctx.D=D;ctx.d={};vm.runInContext('f2bLast={d,D};fail2banPanel(d,D)',ctx);return els.f2b.innerHTML;}
assert.deepStrictEqual([600,3600,86400,604800,2419200,-1].map(ctx.f2bDur),["10m","1h","1d","1w","4w","permanent"]);
let h=render(fixture({sshd:5,"sshd-slow":5,recidive:5}));
assert.strictEqual(chips(h),15);
assert.strictEqual((h.match(/class="f2bgroup"/g)||[]).length,3);
assert.strictEqual((h.match(/<table/g)||[]).length,1);
assert.strictEqual((h.match(/<button[^>]*class="copy"/g)||[]).length,2);
assert.deepStrictEqual([...h.matchAll(/data-cmd="([^"]*)"/g)].map(m=>m[1]),
 ["sudo fail2ban-client set &lt;jail&gt; unbanip &lt;ip&gt;","sudo fail2ban-client status &lt;jail&gt;"]);
assert(h.includes("<td>10m</td>")&&h.includes("<td>1d</td>")&&h.includes("<td>1w</td>"));
assert(h.includes("Banned: Dec 29, 2026, 2:00:00 PM EST"));
assert(h.includes("Expires: Dec 29, 2026, 3:00:00 PM EST"));
assert(/<details class="f2bsettings" data-f2b="settings">/.test(h));
assert(!h.includes('data-f2b="more"'));
const many=fixture({sshd:30,"sshd-slow":2,recidive:1});
h=render(many);
assert.strictEqual(chips(h),18);
assert(h.includes("+15 more"));
const more={target:{closest:()=>({})}};
listeners.click.at(-1)(more);
assert.strictEqual(chips(els.f2b.innerHTML),33);
assert.strictEqual(chips(render(many)),33); // preserved across refresh
listeners.click.at(-1)(more);
assert.strictEqual(chips(els.f2b.innerHTML),18);
const odd=fixture({sshd:2});
odd.fail2ban_jails.jails[2].banned=[
 {ip:"2001:db8::1",banned_at:start,bantime:null,until:null},
 {ip:'<img src=x onerror="1">',banned_at:null,bantime:null,until:null}];
odd.fail2ban_jails.jails[0].ignoreip=[];
h=render(odd);
assert(h.includes("never (permanent)")&&h.includes("Ban time unavailable"));
assert(!h.includes("<img")&&h.includes("&lt;img"));
assert(h.includes("ignore list differs per jail"));
assert(render(fixture({})).includes("No addresses currently banned."));
assert(render({fail2ban_jails:{active:false,jails:[],error:"test"}}).includes("fail2ban is not running"));
console.log("PASS: Fail2ban panel rendering, chips, expansion, tooltips, and shared commands");
