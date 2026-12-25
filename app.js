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

function renderMggvFooter(s) {
  let root = document.getElementById('mggvFooter');
  if (!root) {
    root = document.querySelector('footer') || document.createElement('footer');
    root.id = 'mggvFooter';
    root.className = 'mggv-footer';
    if (!root.isConnected) document.body.appendChild(root);
    root.innerHTML = `
      <div class="mggv-footer-inner">
        <div class="mggv-footer-brand">
          <h2>Mahatma Gandhi Global Vidyapeeth</h2>
          <p class="mggv-footer-tagline">Promotion • Development •\nResearch and Medical Education</p>
          <p class="mggv-footer-council"></p>
          <p class="mggv-footer-address">Sr. No. 88/C, Bahadura, Near Taram Lawn, Umred Road, Dighori Naka, Nagpur - 440024</p>
        </div>
        <div class="mggv-footer-columns"></div>
        <div class="mggv-footer-logos" aria-label="Important external links"></div>
        <div class="mggv-footer-legal">© <span id="mggvYear"></span> MGGV · <a href="contact.html">Contact</a> · <a href="about.html">About</a> · <a href="verification.html">Verification</a></div>
      </div>`;
  }
  if (!document.getElementById('mggvFooterGlobalStyle')) {
    const st = document.createElement('style');
    st.id = 'mggvFooterGlobalStyle';
    st.textContent = `
      .mggv-footer{background:var(--mggv-footer-bg,#09284c);color:#f5f8fc;padding:34px 4vw 18px;text-align:var(--mggv-footer-align,center)}
      .mggv-footer-inner{max-width:1200px;margin:auto}
      .mggv-footer-brand{text-align:center;margin-bottom:22px}
      .mggv-footer-brand h2{color:#fff;margin:0 0 6px}
      .mggv-footer-council{font-size:12px;font-weight:700;letter-spacing:.2px;margin:6px auto;max-width:900px;color:#e8eef6}
      .mggv-footer-columns{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:22px;text-align:left}
      .mggv-footer-column h3{font-size:14px;color:var(--mggv-footer-accent,#d4af62);margin:0 0 10px}
      .mggv-footer-column a{display:block;color:#e6eef8;text-decoration:none;font-size:13px;margin:7px 0}
      .mggv-footer-logos{display:grid;grid-template-columns:repeat(8,minmax(0,1fr));gap:12px;margin:28px auto 22px;max-width:900px}
      .mggv-footer-logo{display:flex;flex-direction:column;align-items:center;gap:8px;color:#fff;text-decoration:none;font-size:12px}
      .mggv-footer-logo img{width:58px;height:58px;object-fit:contain;border-radius:50%;background:#fff;padding:5px;box-sizing:border-box}
      .mggv-footer-legal{border-top:1px solid #ffffff33;padding-top:14px;margin-top:20px;font-size:12px}
      .mggv-footer-legal a{color:#fff;margin:0 6px}
      @media(max-width:700px){.mggv-footer-logos{grid-template-columns:repeat(3,minmax(0,1fr))}.mggv-footer-columns{grid-template-columns:repeat(2,minmax(0,1fr))}}
    `;
    document.head.appendChild(st);
  }
  const cols = root.querySelector('.mggv-footer-columns');
  const logos = root.querySelector('.mggv-footer-logos');
  const defaultFooterSections = [
    {title:'ABOUT MGGV',links:[{label:'About Us',url:'about.html'},{label:'Contact Us',url:'contact.html'}]},
    {title:'COURSES',links:[{label:'All Courses',url:'courses.html'},{label:'Medical & Paramedical',url:'paramedical.html'},{label:'Course Fees',url:'course-fees.html'}]},
    {title:'STUDENT ZONE',links:[{label:'Admission',url:'admission.html'},{label:'Student Login',url:'student-login.html'},{label:'Documents',url:'student-issued-documents.html'}]},
    {title:'COLLEGE ZONE',links:[{label:'College Login',url:'college-login.html'},{label:'Registration',url:'college-registration.html'}]},
    {title:'EXAMINATION',links:[{label:'Timetable',url:'exam-timetable.html'},{label:'Hall Ticket',url:'exam-hall-ticket.html'},{label:'Results',url:'exam-results.html'}]},
    {title:'HELP & SUPPORT',links:[{label:'Contact Support',url:'contact.html'}]}
  ];
  const brand = root.querySelector('.mggv-footer-brand');
  if (brand) {
    const name = brand.querySelector('h2');
    const tagline = brand.querySelector('.mggv-footer-tagline') || brand.querySelector('p');
    let council = brand.querySelector('.mggv-footer-council');
    let address = brand.querySelector('.mggv-footer-address');
    if (!council) { council = document.createElement('p'); council.className = 'mggv-footer-council'; if (tagline) tagline.insertAdjacentElement('afterend', council); else brand.append(council); }
    if (!address) { const ps = brand.querySelectorAll('p'); address = ps[ps.length - 1]; if (!address || address === council || address === tagline) { address = document.createElement('p'); address.className = 'mggv-footer-address'; brand.append(address); } else address.classList.add('mggv-footer-address'); }
    if (name && typeof s.site_name === 'string' && s.site_name.trim()) name.textContent = s.site_name;
    if (tagline && typeof s.tagline === 'string' && s.tagline.trim()) { tagline.textContent = s.tagline; tagline.style.whiteSpace = 'pre-line'; }
    council.textContent = typeof s.council_name === 'string' ? s.council_name : '';
    council.hidden = !council.textContent.trim();
    if (typeof s.address === 'string' && s.address.trim()) address.textContent = s.address;
  }
  const safe = value => {
    try {
      const url = new URL(String(value || ''), location.href);
      return url.protocol === 'https:' || url.origin === location.origin ? url.href : '';
    } catch (error) { return ''; }
  };
  const esc = value => String(value ?? '').replace(/[&<>"']/g, char => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
  }[char]));
  // Treat CMS JSON as untrusted input: malformed rows must never break the public footer.
  const footerSections = (Array.isArray(s.footer_sections) ? s.footer_sections : defaultFooterSections)
    .filter(section => section && typeof section === 'object' && !Array.isArray(section));
  cols.innerHTML = footerSections.map(section => {
    const links = (Array.isArray(section.links) ? section.links : [])
      .filter(link => link && typeof link === 'object' && !Array.isArray(link));
    return '<section class="mggv-footer-column"><h3>' + esc(section.title || '') + '</h3>' +
      links.map(link => {
        const url = safe(link.url);
        return url ? '<a href="' + esc(url) + '">' + esc(link.label || 'Link') + '</a>' : '';
      }).join('') + '</section>';
  }).join('');
  logos.innerHTML = (Array.isArray(s.footer_logos) ? s.footer_logos : []).slice(0, 8)
    .filter(item => item && typeof item === 'object' && !Array.isArray(item)).map(item => {
      const url = safe(item.url), image = safe(item.image);
      return url && image ? '<a class="mggv-footer-logo" href="' + esc(url) +
        '" target="_blank" rel="noopener noreferrer"><img src="' + esc(image) +
        '" alt="' + esc(item.label || 'Important link') + '" loading="lazy" onerror="this.style.display=\'none\'"><span>' +
        esc(item.label || 'Website') + '</span></a>' : '';
    }).join('');
  root.style.setProperty('--mggv-footer-bg', /^#[0-9a-f]{6}$/i.test(s.footer_background || '') ? s.footer_background : '#09284c');
  root.style.setProperty('--mggv-footer-accent', /^#[0-9a-f]{6}$/i.test(s.footer_accent || '') ? s.footer_accent : '#d4af62');
  root.style.setProperty('--mggv-footer-align', s.footer_alignment === 'left' ? 'left' : 'center');
  const year = document.getElementById('mggvYear');
  if (year) year.textContent = String(new Date().getFullYear());
}
  // Public CMS settings: visitors can read; Supabase RLS protects writes.
  window.MGGU.loadSiteSettings = async function () {
    const c = window.supabaseClient;
    if (!c) return null;
    const { data, error } = await c.from('site_settings').select('settings').eq('id', true).maybeSingle();
    if (error) { console.warn('MGGV site settings could not be loaded:', error.message); return null; }
    const s = data && data.settings ? data.settings : {};
    renderMggvFooter(s);
    const safeText = (selector, value) => {
      if (typeof value !== 'string' || !value.trim()) return;
      document.querySelectorAll(selector).forEach(el => { el.textContent = value; });
    };
    const logo = typeof s.logo_url === 'string' ? s.logo_url.trim() : '';
    const safeLogo = /^(assets\/[a-zA-Z0-9_./-]+|https:\/\/[^\s"'<>]+)$/i.test(logo) ? logo : '';
    if (safeLogo) document.querySelectorAll('img[src*="mggv-emblem"], img[alt*="MGGV emblem"], img.mggu-emblem').forEach(el => { el.src = safeLogo; });
    if (s.site_name) safeText('.mggu-title h1, .mggu-brand h1, header h1[data-site-name], header h1', s.site_name);
    if (s.short_name) safeText('[data-site-short-name]', s.short_name);
    if (s.tagline) { safeText('[data-site-tagline], .mggu-title p, header p:not(.cms-header-subtitle)', s.tagline); document.querySelectorAll('[data-site-tagline], .mggu-title p, header p:not(.cms-header-subtitle)').forEach(el => { el.style.whiteSpace = 'pre-line'; }); }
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