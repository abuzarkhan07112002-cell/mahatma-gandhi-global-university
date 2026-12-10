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
      try { const p=await this.currentProfile(); if(!p || p.role!==role) { await window.supabaseClient.auth.signOut(); location.replace(redirect); return null; } return p; }
      catch(e) { console.error(e); location.replace(redirect); return null; }
    }
  };
})();
