// Supabase Database Connection

 const SUPABASE_URL = "https://pjficcpaeymjficrheyc.supabase.co";

const SUPABASE_ANON_KEY = "sb_publishable_xmLdNUygfTntTpRoH6z6LA_Qfwp_0Df";

const supabaseClient = window.supabase.createClient(
    SUPABASE_URL,
    SUPABASE_ANON_KEY
);

console.log("Supabase connection file loaded.");