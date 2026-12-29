"use strict";
// Copy buttons for displayed commands. Nothing here runs commands.
(function(){
  function fallback(text, codeEl){
    let ok=false;
    const ta=document.createElement("textarea");
    ta.value=text; ta.setAttribute("readonly","");
    ta.style.position="fixed"; ta.style.opacity="0"; ta.style.left="-9999px";
    document.body.appendChild(ta);
    ta.select();
    try{ ok=document.execCommand("copy"); }catch(e){ ok=false; }
    document.body.removeChild(ta);
    if(!ok && codeEl){
      const r=document.createRange(); r.selectNodeContents(codeEl);
      const sel=window.getSelection(); sel.removeAllRanges(); sel.addRange(r);
    }
    return ok;
  }
  async function copyText(text, codeEl){
    if(navigator.clipboard && window.isSecureContext){
      try{ await navigator.clipboard.writeText(text); return true; }catch(e){}
    }
    return fallback(text, codeEl);
  }
  document.addEventListener("click", async e=>{
    const btn=e.target.closest("button.copy");
    if(!btn) return;
    const box=btn.closest(".cmd");
    const codeEl=box ? box.querySelector("code") : null;
    const text=btn.getAttribute("data-cmd") || (codeEl ? codeEl.textContent : "");
    const ok=await copyText(text, codeEl);
    const old=btn.getAttribute("data-label") || btn.textContent;
    btn.setAttribute("data-label", old);
    btn.textContent = ok ? "Copied" : "Selected";
    btn.classList.toggle("done", ok);
    if(!ok && box){ const hint=box.querySelector(".copyhint"); if(hint) hint.hidden=false; }
    setTimeout(()=>{ btn.textContent=old; btn.classList.remove("done"); }, 1600);
  });
})();

// Shared renderer for a command with explanation and Copy button.
window.cmdBlock = function(cmd, why, opts){
  opts = opts || {};
  const e = v => String(v ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
  return '<div class="cmd'+(opts.destructive?' destructive':'')+'">'+
    (why ? '<div class="cmdwhy">'+e(why)+(opts.destructive?' <span class="pill-s red">DESTRUCTIVE</span>':'')+'</div>' : (opts.destructive?'<div class="cmdwhy"><span class="pill-s red">DESTRUCTIVE</span></div>':''))+
    '<div class="cmdrow"><code>'+e(cmd)+'</code><button type="button" class="copy" data-cmd="'+e(cmd)+'">Copy</button></div>'+
    '<div class="copyhint" hidden>Clipboard blocked: the command is selected, press Ctrl+C / Cmd+C.</div></div>';
};
