/* MGGU Supabase browser integration bootstrap.
   The publishable/anon key is intended for browser use. Database RLS remains mandatory.
   NEVER put a service_role or secret key in this file. */
(function () {
  const SUPABASE_URL = "https://azefzfmhnjhxigwltgjc.supabase.co";
  const SUPABASE_ANON_KEY = "sb_publishable_8H-sh7ZhdntqRFk-Kw94UA_0tJ4emIm";
  if (!window.supabase || typeof window.supabase.createClient !== "function") {
    console.error("Supabase JS library did not load."); window.supabaseClient = null; return;
  }
  window.supabaseClient = window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
  });
  window.MGGU = {
    async currentProfile() {
      const c=window.supabaseClient; if(!c) throw new Error('Supabase client unavailable');
      const {data:{user},error}=await c.auth.getUser(); if(error) throw error;
      if(!user) return null;
      const {data,error:e}=await c.from('profiles').select('user_id,full_name,role').eq('user_id',user.id).maybeSingle();
      if(e) throw e; return data;
    },
    async requireRole(role, redirect='admin-login.html') {
      try { const p=await this.currentProfile(); if(!p || String(p.role||'').toLowerCase()!==String(role||'').toLowerCase()) { await window.supabaseClient.auth.signOut(); location.replace(redirect); return null; } return p; }
      catch(e) { console.error(e); location.replace(redirect); return null; }
    }
  };

function renderMggvFooter(s){const root=document.getElementById('mggvFooter');if(!root)return;const cols=root.querySelector('.mggv-footer-columns'),logos=root.querySelector('.mggv-footer-logos');const safe=v=>{try{const u=new URL(String(v||''),location.href);return u.protocol==='https:'||u.origin===location.origin?u.href:''}catch(e){return ''}};const esc=v=>String(v??'').replace(/[&<>\"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','\"':'&quot;',\"'\":'&#39;'}[c]));cols.innerHTML=(Array.isArray(s.footer_sections)?s.footer_sections:[]).map(x=>'<section class=\"mggv-footer-column\"><h3>'+esc(x.title||'')+'</h3>'+((Array.isArray(x.links)?x.links:[]).map(y=>{const u=safe(y.url);return u?'<a href=\"'+esc(u)+'\">'+esc(y.label||'Link')+'</a>':''}).join(''))+'</section>').join('');logos.innerHTML=(Array.isArray(s.footer_logos)?s.footer_logos:[]).slice(0,6).map(x=>{const u=safe(x.url),im=safe(x.image);return u&&im?'<a class=\"mggv-footer-logo\" href=\"'+esc(u)+'\" target=\"_blank\" rel=\"noopener noreferrer\"><img src=\"'+esc(im)+'\" alt=\"'+esc(x.label||'Important link')+'\"><span>'+esc(x.label||'Website')+'</span></a>':''}).join('');root.style.setProperty('--mggv-footer-bg',/^#[0-9a-f]{6}$/i.test(s.footer_background||'')?s.footer_background:'#09284c');root.style.setProperty('--mggv-footer-accent',/^#[0-9a-f]{6}$/i.test(s.footer_accent||'')?s.footer_accent:'#d4af62');root.style.setProperty('--mggv-footer-align',s.footer_alignment==='left'?'left':'center');const y=document.getElementById('mggvYear');if(y)y.textContent=String(new Date().getFullYear());}\n  // Public CMS settings: visitors can read; Supabase RLS protects writes.
  window.MGGU.loadSiteSettings = async function () {
    const c = window.supabaseClient;
    if (!c) return null;
    const { data, error } = await c.from('site_settings').select('settings').eq('id', true).maybeSingle();
    if (error) { console.warn('MGGV site settings could not be loaded:', error.message); return null; }
    const s = data && data.settings ? data.settings : {};\n    renderMggvFooter(s);
    const safeText = (selector, value) => {
      if (typeof value !== 'string' || !value.trim()) return;
      document.querySelectorAll(selector).forEach(el => { el.textContent = value; });
    };
    const logo = typeof s.logo_url === 'string' ? s.logo_url.trim() : '';
    const safeLogo = /^(assets\/[a-zA-Z0-9_./-]+|https:\/\/[^\s"'<>]+)$/i.test(logo) ? logo : '';
    if (safeLogo) document.querySelectorAll('img[src*="mggv-emblem"], img[alt*="MGGV emblem"], img.mggu-emblem').forEach(el => { el.src = safeLogo; });
    if (s.site_name) safeText('.mggu-title h1, .mggu-brand h1, header h1[data-site-name], header h1', s.site_name);
    if (s.short_name) safeText('[data-site-short-name]', s.short_name);
    if (s.tagline) safeText('[data-site-tagline], .mggu-title p, header p:not(.cms-header-subtitle)', s.tagline);
    if (s.mission_line) {
      let missionNodes = document.querySelectorAll('[data-site-mission], .mggu-title strong, .mggu-brand strong, header strong');
      if (!missionNodes.length) {
        document.querySelectorAll('header').forEach(header => {
          const line = document.createElement('p'); line.className = 'mggv-cms-mission'; line.setAttribute('data-site-mission', '');
          line.style.cssText = 'white-space:pre-line;margin:6px 0 0;font-weight:700;color:inherit';
          header.appendChild(line);
        });
        missionNodes = document.querySelectorAll('[data-site-mission]');
      }
      missionNodes.forEach(el => { el.textContent = s.mission_line; el.style.whiteSpace = 'pre-line'; });
    }
    if (s.hero_title) safeText('[data-site-hero-title], .hero h2', s.hero_title);
    if (s.hero_text) safeText('[data-site-hero-text], .hero-subtitle', s.hero_text);
    if (s.about_text) safeText('[data-site-about-text], .about p', s.about_text);
    if (s.address) safeText('[data-site-address], .mggu-location-footer p', s.address);
    if (s.phone) safeText('[data-site-phone]', s.phone);
    if (s.email) document.querySelectorAll('[data-site-email]').forEach(el => { el.textContent = s.email; if (el.tagName === 'A') el.href = 'mailto:' + s.email; });
    const primary = /^#[0-9a-f]{6}$/i.test(s.primary_color || '') ? s.primary_color : '';
    const accent = /^#[0-9a-f]{6}$/i.test(s.accent_color || '') ? s.accent_color : '';
    if (primary) document.documentElement.style.setProperty('--mggv-primary', primary);
    if (accent) document.documentElement.style.setProperty('--mggv-accent', accent);
    if (primary) document.querySelectorAll('header, nav').forEach(el => { el.style.backgroundColor = primary; });
    if (primary && accent) document.querySelectorAll('.hero').forEach(el => { el.style.background = 'linear-gradient(120deg,' + primary + ',' + accent + ')'; });
    return s;
  };
  const applyPublicSettings = () => window.MGGU.loadSiteSettings().catch(err => console.warn('MGGV CMS settings:', err));
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', applyPublicSettings, { once: true });
  else applyPublicSettings();

})();
